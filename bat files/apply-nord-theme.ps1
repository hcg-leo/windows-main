$ErrorActionPreference = 'Stop'

function Write-Info { param($msg) Write-Host $msg }
function Write-Err  { param($msg) Write-Host $msg -ForegroundColor Red }

$nppDir = $null
foreach ($candidate in @("$Env:ProgramFiles\Notepad++", "${Env:ProgramFiles(x86)}\Notepad++")) {
    if ($candidate -and (Test-Path (Join-Path $candidate 'notepad++.exe'))) {
        $nppDir = $candidate
        break
    }
}
if (-not $nppDir) {
    Write-Info "Could not find notepad++.exe under Program Files - assuming a standard (non-portable) install."
}

$configDir = Join-Path $Env:APPDATA 'Notepad++'
if ($nppDir -and (Test-Path (Join-Path $nppDir 'doLocalConf.xml'))) {
    $configDir = $nppDir
    Write-Info "doLocalConf.xml found next to notepad++.exe -> Notepad++ is in Local/Portable Conf mode."
    Write-Info "Using '$configDir' instead of %APPDATA%."
}
Write-Info "Config folder: $configDir"

foreach ($dir in @($configDir, (Join-Path $configDir 'themes'))) {
    if (-not (Test-Path $dir)) {
        try {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            Write-Info "Created folder: $dir"
        } catch {
            Write-Err "Could not create '$dir': $_"
            Write-Err "Check that your Windows account has write permission here, and that you are not running this script (or Notepad++) 'as Administrator' while logged in as a normal user - mismatched elevation is a common reason config.xml never gets created."
            exit 1
        }
    }
}

$themePath = Join-Path $configDir 'themes\nord.xml'
if (-not (Test-Path $themePath)) {
    Write-Info "Downloading Nord theme from github.com/nordtheme/notepadplusplus ..."
    $themeUrl = 'https://raw.githubusercontent.com/nordtheme/notepadplusplus/develop/src/xml/nord.xml'
    try {
        Invoke-WebRequest -Uri $themeUrl -OutFile $themePath -UseBasicParsing
    } catch {
        Write-Err "Download failed: $_"
        Write-Err "Check your internet connection / proxy settings, then re-run this script."
        exit 1
    }
} else {
    Write-Info "Nord theme file already present at '$themePath' - not re-downloading."
}

$configPath = Join-Path $configDir 'config.xml'

if (Test-Path $configPath) {
    Write-Info "Existing config.xml found - backing it up and editing in place."
    $backupPath = "$configPath.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"
    Copy-Item -Path $configPath -Destination $backupPath -Force
    Write-Info "Backup saved to: $backupPath"

    try {
        [xml]$xml = Get-Content -Path $configPath -Raw

        $guiConfigs = $xml.NotepadPlus.GUIConfigs
        if (-not $guiConfigs) {
            $guiConfigs = $xml.CreateElement('GUIConfigs')
            $xml.NotepadPlus.AppendChild($guiConfigs) | Out-Null
        }

        $toolBar = $guiConfigs.GUIConfig | Where-Object { $_.name -eq 'ToolBar' }
        if (-not $toolBar) {
            $toolBar = $xml.CreateElement('GUIConfig')
            $toolBar.SetAttribute('name', 'ToolBar')
            $guiConfigs.AppendChild($toolBar) | Out-Null
        }
        $toolBar.InnerText = 'hide'
        if ($toolBar.Attributes['visible']) { $toolBar.SetAttribute('visible', 'no') }

        $stylerTheme = $guiConfigs.GUIConfig | Where-Object { $_.name -eq 'stylerTheme' }
        if (-not $stylerTheme) {
            $stylerTheme = $xml.CreateElement('GUIConfig')
            $stylerTheme.SetAttribute('name', 'stylerTheme')
            $guiConfigs.AppendChild($stylerTheme) | Out-Null
        }
        $stylerTheme.SetAttribute('path', $themePath)

        $darkMode = $guiConfigs.GUIConfig | Where-Object { $_.name -eq 'DarkMode' }
        if (-not $darkMode) {
            $darkMode = $xml.CreateElement('GUIConfig')
            $darkMode.SetAttribute('name', 'DarkMode')
            $guiConfigs.AppendChild($darkMode) | Out-Null
        }
        $nordDarkModeAttrs = @{
            enable                  = 'yes'
            colorTone               = '32'
            customColorTop          = '4207662'
            customColorMenuHotTrack = '6179907'
            customColorActive       = '6179907'
            customColorMain         = '5390907'
            customColorError        = '6971839'
            customColorText         = '15326936'
            customColorDarkText     = '8941153'
            customColorDisabledText = '6968908'
            customColorLinkText     = '13680776'
            customColorEdge         = '6968908'
            customColorHotEdge      = '12689793'
            customColorDisabledEdge = '6968908'
            darkThemeName           = 'nord.xml'
            darkTabUseTheme         = 'yes'
            lightThemeName          = 'nord.xml'
            lightTabUseTheme        = 'yes'
        }
        foreach ($attr in $nordDarkModeAttrs.GetEnumerator()) {
            $darkMode.SetAttribute($attr.Key, $attr.Value)
        }

        $xml.Save($configPath)
    } catch {
        Write-Err "Could not parse/edit the existing config.xml: $_"
        Write-Err "The file may be corrupted. A backup was saved to '$backupPath'."
        Write-Err "You can delete the original config.xml and re-run this script to generate a fresh one."
        exit 1
    }
} else {
    Write-Info "No config.xml found at '$configPath' - creating a new one."
    $newXml = @"
<?xml version="1.0" encoding="Windows-1252" ?>
<NotepadPlus>
    <GUIConfigs>
        <GUIConfig name="ToolBar" visible="no">hide</GUIConfig>
        <GUIConfig name="stylerTheme" path="$themePath" />
        <GUIConfig name="DarkMode" enable="yes" colorTone="32" customColorTop="4207662" customColorMenuHotTrack="6179907" customColorActive="6179907" customColorMain="5390907" customColorError="6971839" customColorText="15326936" customColorDarkText="8941153" customColorDisabledText="6968908" customColorLinkText="13680776" customColorEdge="6968908" customColorHotEdge="12689793" customColorDisabledEdge="6968908" darkThemeName="nord.xml" darkTabUseTheme="yes" lightThemeName="nord.xml" lightTabUseTheme="yes" />
    </GUIConfigs>
</NotepadPlus>
"@
    Set-Content -Path $configPath -Value $newXml -Encoding UTF8
}

Write-Host ""
Write-Host "Done." -ForegroundColor Green
Write-Host "Toolbar   -> hide"
Write-Host "Theme     -> $themePath"
Write-Host "Dark Mode -> enabled, Nord-colored (menu bar, toolbar, tabs, dialogs)"
Write-Host ""
Write-Host "IMPORTANT: Notepad++ only WRITES config.xml when it fully exits."
Write-Host "If Notepad++ is currently running, close every open window first"
Write-Host "(check Task Manager for a lingering notepad++.exe process),"
Write-Host "otherwise it will overwrite what this script just did. Then start"
Write-Host "Notepad++ again. If the menu/toolbar don't look fully updated,"
Write-Host "a full restart (not just close/reopen a document) picks up Dark"
Write-Host "Mode completely - this is Notepad++'s own documented behavior."
