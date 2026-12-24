$OutputEncoding = [Console]::OutputEncoding = [Text.UTF8Encoding]::new()

function prompt {
    $ok = $?
    $e = [char]27
    $path = $PWD.ProviderPath.Replace($HOME, '~')
    $branch = ''
    $folder = $PWD.ProviderPath
    while ($folder) {
        $head = Join-Path $folder '.git\HEAD'
        if (Test-Path -LiteralPath $head) {
            $branch = ' ' + ([IO.File]::ReadAllText($head).Trim() -replace '^ref: refs/heads/' -replace '^([0-9a-f]{7})[0-9a-f]{33}$', '$1')
            break
        }
        $folder = Split-Path $folder
    }
    $color = if ($ok) { '136;192;208' } else { '191;97;106' }
    "$e[38;2;216;222;233m$path$e[38;2;123;136;161m$branch $e[38;2;${color}m>$e[0m "
}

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

$media = "$HOME\Desktop\windows-main\media"

function music($playlist) {
    while ($url = Read-Host 'url') { yt-dlp -x --audio-format mp3 --embed-metadata --embed-thumbnail --convert-thumbnails jpg -o "$media\music\$playlist\%(title)s.%(ext)s" $url }
}

function manga($name, $url) {
    comics-downloader-win-x86-64 -format=epub "-custom-comic-name=$name" "-url=$url" "-output=$media\manga"
}
