<#
.SYNOPSIS
    Builds Guardioes da Clareira for Windows (.exe) and creates a Desktop shortcut with the custom icon.
.PARAMETER SkipTemplateDownload
    Fail instead of downloading Godot 4.8 export templates if they are missing.
#>
param(
    [switch]$SkipTemplateDownload
)

$ErrorActionPreference = "Stop"
$ProjectRoot = $PSScriptRoot
$BuildsDir = Join-Path $ProjectRoot "builds"
$ExePath = Join-Path $BuildsDir "GuardioesDaClareira.exe"
$IconPath = Join-Path $ProjectRoot "assets\icon.ico"

# 1. Locate Godot 4.8 console executable
$GodotExe = $null
$cmd = Get-Command godot_console -ErrorAction SilentlyContinue
if ($cmd) {
    $GodotExe = $cmd.Source
} else {
    $wingetPkg = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages"
    $found = Get-ChildItem -Path $wingetPkg -Recurse -Filter "Godot_v4.8*_console.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { $GodotExe = $found.FullName }
}
if (-not $GodotExe) {
    throw "Godot 4.8 console executable not found. Install via: winget install GodotEngine.GodotEngine"
}

# 2. Ensure Godot 4.8 export templates exist
$TemplatesDir = Join-Path $env:APPDATA "Godot\export_templates\4.8.stable"
$WinTemplate = Join-Path $TemplatesDir "windows_release_x86_64.exe"
if (-not (Test-Path $WinTemplate)) {
    if ($SkipTemplateDownload) {
        throw "Godot 4.8 export templates not found at '$TemplatesDir'."
    }
    Write-Host "Downloading Godot 4.8 export templates (~1 GB, one-time setup)..." -ForegroundColor Cyan
    $TempZip = Join-Path $env:TEMP "Godot_v4.8-stable_export_templates.zip"
    $TempExtract = Join-Path $env:TEMP "Godot_v4.8-stable_templates_extract"
    $Url = "https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz"

    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        & $curl.Source -L --progress-bar -o $TempZip $Url
        if ($LASTEXITCODE -ne 0) { throw "Download failed with curl exit code $LASTEXITCODE" }
    } else {
        $prevProgress = $ProgressPreference
        $ProgressPreference = "SilentlyContinue"
        Invoke-WebRequest -Uri $Url -OutFile $TempZip -UseBasicParsing
        $ProgressPreference = $prevProgress
    }

    Write-Host "Extracting export templates..." -ForegroundColor Cyan
    if (Test-Path $TempExtract) { Remove-Item $TempExtract -Recurse -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($TempZip, $TempExtract)

    New-Item -ItemType Directory -Force -Path $TemplatesDir | Out-Null
    $InnerTemplates = Join-Path $TempExtract "templates"
    if (Test-Path $InnerTemplates) {
        Copy-Item -Path (Join-Path $InnerTemplates "*") -Destination $TemplatesDir -Recurse -Force
    } else {
        Copy-Item -Path (Join-Path $TempExtract "*") -Destination $TemplatesDir -Recurse -Force
    }

    Remove-Item $TempZip -Force -ErrorAction SilentlyContinue
    Remove-Item $TempExtract -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "Export templates installed to $TemplatesDir" -ForegroundColor Green
}

# 3. Export Windows release build
New-Item -ItemType Directory -Force -Path $BuildsDir | Out-Null
Write-Host "Exporting GuardioesDaClareira.exe..." -ForegroundColor Cyan
& $GodotExe --headless --path $ProjectRoot --export-release "Windows Desktop" $ExePath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $ExePath)) {
    throw "Godot export failed with exit code $LASTEXITCODE"
}

# 4. Create Windows Desktop shortcut (.lnk) with custom icon
# Construct accented characters via [char] so Windows PowerShell 5.1 never mangles UTF-8 without BOM.
$GameDisplayName = "Guardi" + [char]0x00F5 + "es da Clareira"
$DesktopDir = [Environment]::GetFolderPath("Desktop")
$MojibakeShortcut = Join-Path $DesktopDir ("Guardi" + [char]0x00C3 + [char]0x00B5 + "es da Clareira.lnk")
if (Test-Path -LiteralPath $MojibakeShortcut) {
    Remove-Item -LiteralPath $MojibakeShortcut -Force -ErrorAction SilentlyContinue
}
$ShortcutPath = Join-Path $DesktopDir "$GameDisplayName.lnk"
$WshShell = New-Object -ComObject WScript.Shell
$Shortcut = $WshShell.CreateShortcut($ShortcutPath)
$Shortcut.TargetPath = $ExePath
$Shortcut.WorkingDirectory = $BuildsDir
$Shortcut.Description = $GameDisplayName
if (Test-Path $IconPath) {
    $Shortcut.IconLocation = "$IconPath,0"
}
$Shortcut.Save()

Write-Host ""
Write-Host "Build concluido com sucesso!" -ForegroundColor Green
Write-Host "  Executavel: $ExePath"
Write-Host "  Atalho:     $ShortcutPath"
