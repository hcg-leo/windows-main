$OutputEncoding = [Console]::OutputEncoding = [Text.UTF8Encoding]::new()

function Get-GitState {
    $folder = $PWD.ProviderPath
    while ($folder -and -not (Test-Path -LiteralPath "$folder\.git")) { $folder = Split-Path $folder }
    if (-not $folder) { return }
    $lines = @(git --no-optional-locks status --porcelain=v2 --branch 2>$null)
    if (-not $lines) { return }
    $state = @{ head = ''; oid = '' ; ab = '' }
    foreach ($line in $lines -like '# branch.*') { $name, $value = $line.Substring(9) -split ' ', 2; $state[$name] = $value }
    $text = if ($state.head -eq '(detached)') { $state.oid.Substring(0, 7) } else { $state.head }
    if ($lines -notlike '#*') { $text += '*' }
    if ($state.ab -match '^\+(\d+) -(\d+)$') {
        if ($matches[1] -ne '0') { $text += " $([char]0x2191)$($matches[1])" }
        if ($matches[2] -ne '0') { $text += " $([char]0x2193)$($matches[2])" }
    }
    " $text"
}

function prompt {
    $ok = $?
    $code = $global:LASTEXITCODE
    $e = [char]27
    $path = $PWD.ProviderPath.Replace($HOME, '~')
    $color = if ($ok) { '136;192;208' } else { '191;97;106' }
    "$e[38;2;216;222;233m$path$e[38;2;123;136;161m$(Get-GitState) $e[38;2;${color}m>$e[0m "
    $global:LASTEXITCODE = $code
}

Register-ArgumentCompleter -Native -CommandName git, g -ScriptBlock {
    param($word, $line, $at)
    $said = @($line.CommandElements | ForEach-Object { "$_" })
    $list = if ($said.Count -lt 2 -or ($said.Count -eq 2 -and $word)) {
        git --list-cmds=list-mainporcelain,list-ancillarymanipulators,alias
    } elseif ($said[1] -in 'add', 'restore', 'rm', 'stage') {
        git status --porcelain | ForEach-Object { $_.Substring(3).Trim('"') }
    } else {
        git for-each-ref --format='%(refname:short)' refs/heads refs/remotes refs/tags
        if ($said[1] -in 'push', 'pull', 'fetch') { git remote }
    }
    $list | Where-Object { $_ -like "$word*" } | ForEach-Object { if ($_ -match ' ') { "'$_'" } else { $_ } }
}

function g { if ($args) { git @args } else { lazygit } }

if (Get-Module PSReadLine) {
    Set-PSReadLineOption -BellStyle None -HistoryNoDuplicates -Colors @{
        Command = [ConsoleColor]::Cyan; Parameter = [ConsoleColor]::Gray; Operator = [ConsoleColor]::Gray
        String = [ConsoleColor]::Green; Number = [ConsoleColor]::Magenta; Variable = [ConsoleColor]::White
        Keyword = [ConsoleColor]::Blue; Type = [ConsoleColor]::DarkCyan; Comment = [ConsoleColor]::DarkGray
        Error = [ConsoleColor]::Red; Default = [ConsoleColor]::White
    }
    Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
    Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
}

$media = "$HOME\Desktop\windows\media"

function music($playlist) {
    while ($url = Read-Host 'url') { yt-dlp -x --audio-format mp3 --embed-metadata --embed-thumbnail --convert-thumbnails jpg -o "$media\music\$playlist\%(title)s.%(ext)s" $url }
}

function manga($name, $url) {
    comics-downloader-win-x86-64 -format=epub "-custom-comic-name=$name" "-url=$url" "-output=$media\manga"
}
