function Set-Policy($key, $extensions) {
    if (-not (Test-Path $key)) { [void](New-Item $key -Force) }
    Set-ItemProperty $key ExtensionSettings ($extensions | ConvertTo-Json -Depth 5 -Compress)
}

function Get-Extensions($browser) {
    (Read-Json (Join-Path $config 'extensions.json')).$browser.PSObject.Properties
}

function Get-Bookmarks {
    $html = [IO.File]::ReadAllText((Join-Path $config 'helium\bookmarks.html'))
    $id = 3
    $links = foreach ($link in [regex]::Matches($html, '<A HREF="([^"]+)"[^>]*>([^<]*)</A>')) {
        $id++
        @{ id = "$id"; type = 'url'; name = [Net.WebUtility]::HtmlDecode($link.Groups[2].Value); url = [Net.WebUtility]::HtmlDecode($link.Groups[1].Value) }
    }
    $folder = { param($number, $name, $children) @{ id = "$number"; type = 'folder'; name = $name; children = @($children) } }
    @{
        version = 1
        roots   = @{
            bookmark_bar = & $folder 1 'Bookmarks bar' $links
            other        = & $folder 2 'Other bookmarks' @()
            synced       = & $folder 3 'Mobile bookmarks' @()
        }
    } | ConvertTo-Json -Depth 8
}

function Set-Helium {
    $data = Join-Path $env:LOCALAPPDATA 'imput\Helium\User Data'
    if (Test-Path (Join-Path $data 'Local State')) { return 'your profile is left alone' }
    $default = New-Folder (Join-Path $data 'Default')
    $flags = (Read-Json (Join-Path $config 'helium\flags.json')).enabled_flags
    [IO.File]::WriteAllText((Join-Path $data 'Local State'), (@{ browser = @{ enabled_labs_experiments = $flags } } | ConvertTo-Json -Depth 5))
    [IO.File]::WriteAllText((Join-Path $default 'Bookmarks'), (Get-Bookmarks))
    Copy-Item (Join-Path $config 'helium\preferences.json') (Join-Path $default 'Preferences')
    [IO.File]::WriteAllText((Join-Path $data 'First Run'), '')
    'flags, layout and bookmarks'
}

function Get-LibreWolfProfile {
    $base = Join-Path $env:APPDATA 'librewolf'
    $ini = Join-Path $base 'profiles.ini'
    if (-not (Test-Path $ini)) { return }
    $section = ''
    $default = $null
    foreach ($line in [IO.File]::ReadAllLines($ini)) {
        if ($line -match '^\[(.+)\]') { $section = $matches[1] }
        elseif ($section -like 'Install*' -and $line -match '^Default=(.+)$') { $default = $matches[1] }
    }
    if (-not $default) { return }
    if ([IO.Path]::IsPathRooted($default)) { $default } else { Join-Path $base $default.Replace('/', '\') }
}

function Set-LibreWolf {
    $exe = Join-Path $env:ProgramFiles 'LibreWolf\librewolf.exe'
    if (-not (Test-Path $exe)) { throw 'librewolf is not installed' }
    $settings = [ordered]@{ '*' = @{ installation_mode = 'allowed'; allowed_types = @('dictionary', 'extension', 'sitepermission', 'theme') } }
    foreach ($extension in Get-Extensions 'librewolf') {
        $settings[$extension.Value] = @{
            installation_mode = 'normal_installed'
            install_url       = "https://addons.mozilla.org/firefox/downloads/latest/$($extension.Name)/latest.xpi"
            private_browsing  = $extension.Name -eq 'ublock-origin'
        }
    }
    Set-Policy 'HKLM:\SOFTWARE\Policies\Mozilla\LibreWolf' $settings
    Copy-Item (Join-Path $config 'librewolf\librewolf.overrides.cfg') (New-Folder (Join-Path $env:USERPROFILE '.librewolf')) -Force
    $folder = Get-LibreWolfProfile
    if (-not $folder) {
        $first = Start-Process $exe @('--headless', 'about:blank') -PassThru
        $deadline = (Get-Date).AddSeconds(60)
        while (-not ($folder = Get-LibreWolfProfile) -and (Get-Date) -lt $deadline) { Start-Sleep 1 }
        Start-Sleep 5
        Get-CimInstance Win32_Process -Filter "Name = 'librewolf.exe'" | Where-Object { $_.CommandLine -like '*--headless*' -or $_.ParentProcessId -eq $first.Id } |
            ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        if (-not $folder) { throw 'librewolf made no profile, open it once and run setup config again' }
    }
    Copy-Item (Join-Path $config 'librewolf\chrome') $folder -Recurse -Force
    'extensions, settings and theme'
}

function Set-Browsers($names) {
    if ($names -contains 'helium') { Step 'helium' 'flags, layout and bookmarks if there is no profile' { Set-Helium } }
    if ($names -contains 'librewolf') { Step 'librewolf' 'extensions, settings and square nord theme' { Set-LibreWolf } }
}
