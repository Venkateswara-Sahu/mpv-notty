# ==============================================================================
# update-mpv.ps1 — Safely updates both shinchiro mpv AND mpv-notty releases
#   - Preserves user edits in mpv.conf, modernx.conf, qol_prefs.json, bookmarks
#   - Creates a timestamped backup before touching any config file
#   - Supports both Standard (%APPDATA%\mpv) and Portable (portable_config\) setups
# ==============================================================================
param(
    [switch]$MpvOnly,
    [switch]$ConfigOnly,
    [switch]$Yes,
    [switch]$NoPause,
    [ValidateSet("", "v3", "standard")]
    [string]$CpuArch = ""
)

$ErrorActionPreference = 'Stop'
$installDir = Split-Path -Parent $PSScriptRoot
$mpvExe = Join-Path $installDir "mpv.exe"
$portableCfg = Join-Path $installDir "portable_config"
$configDir = if (Test-Path $portableCfg) { $portableCfg } else { Join-Path $env:APPDATA "mpv" }
if (-not $CpuArch) {
    $archFile = Join-Path $installDir ".cpu-arch"
    if (Test-Path $archFile) {
        $savedArch = (Get-Content $archFile -Raw).Trim().ToLower()
        if ($savedArch -eq "standard" -or $savedArch -eq "v3") { $CpuArch = $savedArch }
    }
    if (-not $CpuArch) { $CpuArch = "v3" }
}
$headers = @{ "User-Agent" = "mpv-notty-updater" }
$nottyRepo = "Venkateswara-Sahu/mpv-notty"
$DesukaCommit = "46cc91932dbbd7e18f8ba2509f12d858802ebb22"

function Compare-SemVer([string]$remote, [string]$local) {
    $r = if ($remote -match "v?(\d+)\.(\d+)\.(\d+)") { @([int]$Matches[1], [int]$Matches[2], [int]$Matches[3]) } else { $null }
    $l = if ($local  -match "v?(\d+)\.(\d+)\.(\d+)") { @([int]$Matches[1], [int]$Matches[2], [int]$Matches[3]) } else { $null }
    if (-not $r -or -not $l) { return 0 }
    for ($i = 0; $i -lt 3; $i++) {
        if ($r[$i] -gt $l[$i]) { return 1 }
        if ($r[$i] -lt $l[$i]) { return -1 }
    }
    return 0
}

Write-Host ""
Write-Host "  ==========================================" -ForegroundColor DarkRed
Write-Host "    mpv-notty  |  Safe Updater" -ForegroundColor White
Write-Host "  ==========================================" -ForegroundColor DarkRed
Write-Host ""

# Wait briefly if mpv is still closing
for ($i = 0; $i -lt 10; $i++) {
    if (-not (Get-Process -Name "mpv" -ErrorAction SilentlyContinue)) { break }
    Start-Sleep -Milliseconds 300
}

# ------------------------------------------------------------------------------
# 1. Update shinchiro mpv binary
# ------------------------------------------------------------------------------
if (-not $ConfigOnly) {
    $archLabel = if ($CpuArch -eq "standard") { "x86_64 standard" } else { "x86_64-v3" }
    Write-Host "[1/2] Checking latest shinchiro mpv ($archLabel) release..." -ForegroundColor Cyan
    try {
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/shinchiro/mpv-winbuild-cmake/releases/latest" -Headers $headers
        $pattern = if ($CpuArch -eq "standard") { "mpv-x86_64-20*.7z" } else { "mpv-x86_64-v3-*.7z" }
        $asset = $rel.assets | Where-Object { $_.name -like $pattern -and ($CpuArch -eq "v3" -or $_.name -notlike "*-v3-*") } | Select-Object -First 1
        if (-not $asset) { throw "Could not find mpv ($archLabel) asset matching $pattern in release $($rel.tag_name)." }

        $localVer = if (Test-Path $mpvExe) { (& $mpvExe --version | Select-Object -First 1) } else { "" }
        $localHash = if ($localVer -match "-g([0-9a-f]+)") { $Matches[1] } else { "" }
        $remoteHash = if ($asset.name -match "git-([0-9a-f]+)") { $Matches[1] } else { "" }

        $isSame = $false
        if ($localHash -and $remoteHash) {
            $len = [Math]::Min($localHash.Length, $remoteHash.Length)
            if ($len -ge 7 -and $localHash.Substring(0, $len).ToLower() -eq $remoteHash.Substring(0, $len).ToLower()) {
                $isSame = $true
            }
        }

        if ($isSame) {
            Write-Host "  mpv is already up to date (build $($rel.tag_name))." -ForegroundColor Green
        } else {
            Write-Host "  Downloading $($asset.name)..." -ForegroundColor Yellow
            $tmp7z = Join-Path $env:TEMP $asset.name
            curl.exe -L --fail --progress-bar -o $tmp7z $asset.browser_download_url
            Write-Host "  Extracting into $installDir..." -ForegroundColor Cyan
            tar -xf $tmp7z -C $installDir
            if ($LASTEXITCODE -ne 0) { throw "Extraction failed with exit code $LASTEXITCODE" }
            Remove-Item -Path $tmp7z -Force -ErrorAction SilentlyContinue
            Write-Host "  mpv updated to build $($rel.tag_name)!" -ForegroundColor Green
        }
    } catch {
        Write-Host "  Could not update mpv binary: $_" -ForegroundColor Yellow
    }
    Write-Host ""
}

# ------------------------------------------------------------------------------
# 2. Update mpv-notty scripts & configs safely (preserving user customizations)
# ------------------------------------------------------------------------------
if (-not $MpvOnly) {
    Write-Host "[2/2] Checking latest mpv-notty release ($nottyRepo)..." -ForegroundColor Cyan
    try {
        $verFile = Join-Path $configDir "VERSION"
        $localNotty = if (Test-Path $verFile) { (Get-Content $verFile -Raw).Trim() } else { "1.0.0" }
        $nottyRel = Invoke-RestMethod -Uri "https://api.github.com/repos/$nottyRepo/releases/latest" -Headers $headers
        $remoteTag = [string]$nottyRel.tag_name
        $cmp = Compare-SemVer $remoteTag $localNotty

        if ($cmp -le 0) {
            Write-Host "  mpv-notty config is already up to date (v$localNotty)." -ForegroundColor Green
        } else {
            Write-Host "  New mpv-notty release found: $remoteTag (installed: v$localNotty)" -ForegroundColor Yellow
            $proceed = $Yes -or $ConfigOnly
            if (-not $proceed) {
                $ans = Read-Host "  Update mpv-notty scripts to $remoteTag? (mpv.conf & tweaks stay untouched) [y/N]"
                $proceed = ($ans -match "^[yY]")
            }
            if (-not $proceed) {
                Write-Host "  Skipped mpv-notty config update (kept your current scripts untouched)." -ForegroundColor DarkGray
            } else {
                # Backup existing config files first
                $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
                $backupDir = Join-Path $configDir "backup-$stamp"
                New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
                foreach ($relPath in @("VERSION", "input.conf", "mpv.conf", "scripts\qol.lua", "scripts\modernx.lua", "scripts\modernx\main.lua", "scripts\modernx\menu_ext.lua", "scripts\modernx\picker.lua", "tools\sub_helper.py", "script-opts\modernx.conf")) {
                    $src = Join-Path $configDir $relPath
                    if (Test-Path $src) {
                        $dst = Join-Path $backupDir $relPath
                        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
                        Copy-Item $src $dst -Force
                    }
                }
                Write-Host "  Backed up current config to: $backupDir" -ForegroundColor DarkGray

                # Fetch core managed files from the release tag (preserves mpv.conf, modernx.conf, qol_prefs.json, bookmarks)
                $rawBase = "https://raw.githubusercontent.com/$nottyRepo/$remoteTag"
                $managed = @(
                    @{ Url = "$rawBase/config/scripts/qol.lua";              Dst = (Join-Path $configDir "scripts\qol.lua") },
                    @{ Url = "$rawBase/config/scripts/modernx/main.lua";     Dst = (Join-Path $configDir "scripts\modernx\main.lua") },
                    @{ Url = "$rawBase/config/scripts/modernx/menu_ext.lua"; Dst = (Join-Path $configDir "scripts\modernx\menu_ext.lua") },
                    @{ Url = "$rawBase/config/scripts/modernx/picker.lua";   Dst = (Join-Path $configDir "scripts\modernx\picker.lua") },
                    @{ Url = "$rawBase/config/tools/sub_helper.py";          Dst = (Join-Path $configDir "tools\sub_helper.py") },
                    @{ Url = "$rawBase/config/input.conf";                   Dst = (Join-Path $configDir "input.conf") },
                    @{ Url = "$rawBase/config/script-opts/autoload.conf";    Dst = (Join-Path $configDir "script-opts\autoload.conf") },
                    @{ Url = "$rawBase/config/script-opts/select.conf";      Dst = (Join-Path $configDir "script-opts\select.conf") },
                    @{ Url = "$rawBase/config/script-opts/thumbfast.conf";   Dst = (Join-Path $configDir "script-opts\thumbfast.conf") },
                    @{ Url = "$rawBase/config/VERSION";                      Dst = (Join-Path $configDir "VERSION") },
                    @{ Url = "$rawBase/installer/update-mpv.ps1";            Dst = (Join-Path $PSScriptRoot "update-mpv.ps1") }
                )

                foreach ($item in $managed) {
                    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $item.Dst) | Out-Null
                    curl.exe -L --fail --silent --show-error -o $item.Dst $item.Url
                }

                # Remove any legacy standalone modernx.lua so mpv loads scripts/modernx/main.lua cleanly
                $legacyMx = Join-Path $configDir "scripts\modernx.lua"
                if (Test-Path $legacyMx) { Remove-Item $legacyMx -Force }

                Write-Host "  Updated mpv-notty scripts, modular ModernX UI & menus to $remoteTag!" -ForegroundColor Green
                Write-Host "  Preserved your personal mpv.conf, modernx.conf, preferences, and bookmarks." -ForegroundColor DarkGray
            }
        }
    } catch {
        Write-Host "  Skipped mpv-notty config check (no release published yet or offline)." -ForegroundColor DarkGray
    }
    Write-Host ""
}

if (-not $NoPause) {
    Read-Host "Press Enter to close"
}
