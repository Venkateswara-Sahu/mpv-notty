<#
.SYNOPSIS
  Cleanly uninstalls mpv-notty (binaries, Start Menu, User PATH, and HKCU file associations).
  Asks before deleting your %APPDATA%\mpv configuration and watch history.
#>
$ErrorActionPreference = 'Continue'

$InstallDir = Join-Path $env:LOCALAPPDATA "Programs\mpv"
$ConfigDir  = Join-Path $env:APPDATA "mpv"
$StartMenu  = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\mpv.lnk"

Write-Host ""
Write-Host "Uninstalling mpv-notty..." -ForegroundColor Yellow

# 1. Remove Start Menu shortcut
if (Test-Path $StartMenu) {
    Remove-Item $StartMenu -Force
    Write-Host "  Removed Start Menu shortcut" -ForegroundColor Gray
}

# 2. Remove from User PATH
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
if ($userPath -and $userPath -like "*$InstallDir*") {
    $parts = ($userPath -split ";") | Where-Object { $_ -and ($_ -ne $InstallDir) }
    [Environment]::SetEnvironmentVariable("Path", ($parts -join ";"), "User")
    Write-Host "  Removed $InstallDir from User PATH" -ForegroundColor Gray
}

# 3. Remove HKCU file associations & capabilities cleanly
$classesRoot = "HKCU:\Software\Classes"
Get-ChildItem -Path $classesRoot -ErrorAction SilentlyContinue |
    Where-Object { $_.PSChildName -like "io.mpv.*" } |
    ForEach-Object { Remove-Item $_.PSPath -Recurse -Force -ErrorAction SilentlyContinue }

foreach ($ext in @(".mkv",".mp4",".m4v",".webm",".avi",".mov",".wmv",".flv",".f4v",".ts",".m2ts",".mts",".mpg",".mpeg",".ogv",".ogm",".3gp",".3g2",".vob",".asf",".rmvb",".divx",".m3u",".m3u8")) {
    Remove-ItemProperty -Path "$classesRoot\$ext\OpenWithProgIds" -Name "io.mpv$ext" -ErrorAction SilentlyContinue
}
Remove-Item "$classesRoot\Applications\mpv.exe" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item "$classesRoot\SystemFileAssociations\video\OpenWithList\mpv.exe" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item "HKCU:\Software\Clients\Media\mpv" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item "HKCU:\Software\Microsoft\Windows\CurrentVersion\App Paths\mpv.exe" -Recurse -Force -ErrorAction SilentlyContinue
Remove-ItemProperty -Path "HKCU:\Software\RegisteredApplications" -Name "mpv" -ErrorAction SilentlyContinue
Write-Host "  Cleaned HKCU file associations" -ForegroundColor Gray

# 4. Remove mpv install folder
if (Test-Path $InstallDir) {
    Remove-Item $InstallDir -Recurse -Force
    Write-Host "  Removed $InstallDir" -ForegroundColor Gray
}

# 5. Ask before removing user configs & watch history
if (Test-Path $ConfigDir) {
    $ans = Read-Host "Also delete your config & watch history in $ConfigDir? [y/N]"
    if ($ans -match "^[Yy]") {
        Remove-Item $ConfigDir -Recurse -Force
        Write-Host "  Removed $ConfigDir" -ForegroundColor Gray
    } else {
        Write-Host "  Kept your config in $ConfigDir" -ForegroundColor Cyan
    }
}

Write-Host ""
Write-Host "Uninstall complete." -ForegroundColor Green
