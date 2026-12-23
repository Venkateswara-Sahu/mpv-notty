<#
.SYNOPSIS
  mpv-notty installer for Windows 10/11 (x64) — Zero binaries committed to git.
  Downloads pinned official upstream releases (shinchiro mpv, ModernX, thumbfast, autoload,
  Anime4K Fast, mpv-menu-plugin), applies shared modernx_patches.json, compiles mpv-launcher.cs
  locally, and installs cleanly.

.PARAMETER Mode
  Optional non-interactive mode: Portable | Standard | DefaultPlayer
.PARAMETER PortableDir
  Destination folder when Mode is Portable (default: .\mpv-notty-portable)
.PARAMETER CpuArch
  shinchiro build variant: v3 (default, 2015+ Intel/AMD AVX2 CPUs) or standard (older x64 CPUs)
#>
param(
    [ValidateSet("", "Portable", "Standard", "DefaultPlayer")]
    [string]$Mode = "",
    [string]$PortableDir = "",
    [ValidateSet("", "Laptop", "Dedicated")]
    [string]$GpuProfile = "",
    [ValidateSet("v3", "standard")]
    [string]$CpuArch = "v3"
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $PSScriptRoot
$Headers = @{ "User-Agent" = "mpv-notty-installer" }

# Pinned upstream commit SHAs (verified in CI against installer/modernx_patches.json)
$DesukaCommit    = "46cc91932dbbd7e18f8ba2509f12d858802ebb22"
$ThumbfastCommit = "330d25ff55c749046051370a2afe5cd045e8f9fe"
$AutoloadCommit  = "af4a2cd74959d5f734f3d772dae7362c661cf740"

function Apply-ModernXPatches([string]$MxPath, [string]$ManifestPath, [string]$Platform = "windows") {
    $mxText = [System.IO.File]::ReadAllText($MxPath, [System.Text.Encoding]::UTF8).Replace("`r`n", "`n")
    $manifest = [System.IO.File]::ReadAllText($ManifestPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    foreach ($p in $manifest) {
        $plats = @($p.platforms)
        if ($plats.Count -gt 0 -and -not ($plats -contains "all") -and -not ($plats -contains $Platform)) {
            continue
        }
        $old = ([string]$p.old).Replace("`r`n", "`n")
        $new = ([string]$p.new).Replace("`r`n", "`n")
        $idx = $mxText.IndexOf($old, [System.StringComparison]::Ordinal)
        if ($idx -ge 0) {
            $mxText = $mxText.Substring(0, $idx) + $new + $mxText.Substring($idx + $old.Length)
        } elseif ($mxText.IndexOf($new, [System.StringComparison]::Ordinal) -lt 0) {
            Write-Host "  Warning: ModernX patch anchor not found ($($p.id))" -ForegroundColor Yellow
        }
    }
    [System.IO.File]::WriteAllText($MxPath, $mxText, (New-Object System.Text.UTF8Encoding($false)))
}

Write-Host ""
Write-Host "  ==========================================" -ForegroundColor DarkRed
Write-Host "    mpv-notty  |  Windows Setup" -ForegroundColor White
Write-Host "  ==========================================" -ForegroundColor DarkRed
Write-Host ""

$interactive = (-not $Mode)
if (-not $Mode) {
    Write-Host "Choose how you want to install mpv-notty:" -ForegroundColor Cyan
    Write-Host "  [1] Portable (Try it safely — zero registry, zero PATH, zero Start Menu changes)"
    Write-Host "  [2] Standard Install (Installs to LocalAppData + Start Menu, keeps your current default player)"
    Write-Host "  [3] Standard + Default Video Player (Also registers video formats and opens Windows Default Apps)"
    Write-Host ""
    $pick = Read-Host "Enter 1, 2, or 3 [default: 2]"
    switch ($pick) {
        "1" { $Mode = "Portable" }
        "3" { $Mode = "DefaultPlayer" }
        default { $Mode = "Standard" }
    }
}

if (-not $GpuProfile) {
    if ($interactive) {
        Write-Host ""
        Write-Host "GPU / Performance profile:" -ForegroundColor Cyan
        Write-Host "  [1] Laptop / Integrated GPU (Recommended — cool, quiet, 4K-safe)"
        Write-Host "  [2] Dedicated GPU (GTX / RTX / RX — enables profile=high-quality)"
        $gpuPick = Read-Host "Enter 1 or 2 [default: 1]"
        $GpuProfile = if ($gpuPick -eq "2") { "Dedicated" } else { "Laptop" }
    } else {
        $GpuProfile = "Laptop"
    }
}
$useHighQuality = ($GpuProfile -eq "Dedicated")

if ($Mode -eq "Portable") {
    if (-not $PortableDir) {
        $PortableDir = Join-Path (Get-Location) "mpv-notty-portable"
    }
    $InstallDir = $PortableDir
    $ConfigDir  = Join-Path $InstallDir "portable_config"
} else {
    $InstallDir = Join-Path $env:LOCALAPPDATA "Programs\mpv"
    $ConfigDir  = Join-Path $env:APPDATA "mpv"
}

$ScriptsDir    = Join-Path $ConfigDir "scripts"
$ScriptOptsDir = Join-Path $ConfigDir "script-opts"
$ShadersDir    = Join-Path $ConfigDir "shaders"
$FontsDir      = Join-Path $ConfigDir "fonts"
$ToolsDir      = Join-Path $ConfigDir "tools"
$TmpDir        = Join-Path $env:TEMP ("mpv_nocturne_dl_" + [Guid]::NewGuid().ToString("N").Substring(0, 8))

# Preserve any existing vanilla mpv config cleanly (Move-Item avoids leftover script conflicts like uosc/modernz)
if ($Mode -ne "Portable" -and (Test-Path $ConfigDir)) {
    $isAlreadyNotty = (Test-Path (Join-Path $ConfigDir "VERSION")) -or (Test-Path (Join-Path $ConfigDir "scripts\qol.lua"))
    $existingItems  = Get-ChildItem -Path $ConfigDir -Force -ErrorAction SilentlyContinue
    if (-not $isAlreadyNotty -and $existingItems -and $existingItems.Count -gt 0) {
        $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
        $backupDir = Join-Path $env:APPDATA "mpv-backup-before-notty-$stamp"
        Move-Item -Path $ConfigDir -Destination $backupDir -Force
        Write-Host ""
        Write-Host "Backed up your existing mpv config to: $backupDir" -ForegroundColor Cyan
        Write-Host "(Running uninstall.ps1 will offer to restore it automatically.)" -ForegroundColor DarkGray
    }
}

New-Item -ItemType Directory -Force -Path $InstallDir, $ConfigDir, $ScriptsDir, $ScriptOptsDir, $ShadersDir, $FontsDir, $ToolsDir, $TmpDir | Out-Null

try {
    # 1. Download official shinchiro mpv build
    Write-Host ""
    Write-Host "[1/6] Downloading official shinchiro mpv ($CpuArch)..." -ForegroundColor Yellow
    $sRel = Invoke-RestMethod -Uri "https://api.github.com/repos/shinchiro/mpv-winbuild-cmake/releases/latest" -Headers $Headers
    $pattern = if ($CpuArch -eq "v3") { "mpv-x86_64-v3-*.7z" } else { "mpv-x86_64-20*.7z" }
    $mpvAsset = $sRel.assets | Where-Object { $_.name -like $pattern } | Select-Object -First 1
    if (-not $mpvAsset) { throw "Could not find shinchiro asset matching $pattern" }
    $mpv7z = Join-Path $TmpDir $mpvAsset.name
    curl.exe -L --fail --progress-bar -o $mpv7z $mpvAsset.browser_download_url
    tar -xf $mpv7z -C $InstallDir
    if ($LASTEXITCODE -ne 0) { throw "Failed to extract mpv archive via tar" }

    # 2. Download pinned upstream scripts, UI, icons & Anime4K Fast shaders
    Write-Host "[2/6] Downloading ModernX UI, thumbfast, autoload, Anime4K Fast & mpv-menu-plugin..." -ForegroundColor Yellow

    # ModernX (Desuka fork) + flag-assets + Fluent icons (pinned commit)
    $desukaBase = "https://raw.githubusercontent.com/AlwaysBorderRadius/mpv-desuka/$DesukaCommit/portable_config"
    curl.exe -L --fail --silent --show-error -o (Join-Path $ScriptsDir "modernx.lua") "$desukaBase/scripts/modernx.lua"
    curl.exe -L --fail --silent --show-error -o (Join-Path $ScriptsDir "flag-assets.lua") "$desukaBase/scripts/flag-assets.lua"
    curl.exe -L --fail --silent --show-error -o (Join-Path $FontsDir "fluent-system-icons.ttf") "$desukaBase/fonts/fluent-system-icons.ttf"

    # thumbfast + autoload (pinned commits)
    curl.exe -L --fail --silent --show-error -o (Join-Path $ScriptsDir "thumbfast.lua") "https://raw.githubusercontent.com/po5/thumbfast/$ThumbfastCommit/thumbfast.lua"
    curl.exe -L --fail --silent --show-error -o (Join-Path $ScriptsDir "autoload.lua") "https://raw.githubusercontent.com/mpv-player/mpv/$AutoloadCommit/TOOLS/lua/autoload.lua"

    # mpv-menu-plugin (native Windows 11 right-click menu + C++ file dialogs)
    $menuRel = Invoke-RestMethod -Uri "https://api.github.com/repos/tsl0922/mpv-menu-plugin/releases/latest" -Headers $Headers
    $menuAsset = $menuRel.assets | Where-Object { $_.name -eq "menu.zip" } | Select-Object -First 1
    $menuZip = Join-Path $TmpDir "menu.zip"
    $menuOut = Join-Path $TmpDir "menu_extract"
    curl.exe -L --fail --silent --show-error -o $menuZip $menuAsset.browser_download_url
    Expand-Archive -Path $menuZip -DestinationPath $menuOut -Force
    Get-ChildItem -Path $menuOut -Recurse -File | Where-Object { $_.Name -in @("menu.dll", "dyn_menu.lua", "dialog.lua") } |
        ForEach-Object { Copy-Item $_.FullName -Destination (Join-Path $ScriptsDir $_.Name) -Force }

    # Anime4K v4 Fast shaders
    $a4kRel = Invoke-RestMethod -Uri "https://api.github.com/repos/bloc97/Anime4K/releases/latest" -Headers $Headers
    $a4kAsset = $a4kRel.assets | Where-Object { $_.name -like "Anime4K_v*.zip" } | Select-Object -First 1
    $a4kZip = Join-Path $TmpDir "anime4k.zip"
    $a4kOut = Join-Path $TmpDir "anime4k_extract"
    curl.exe -L --fail --silent --show-error -o $a4kZip $a4kAsset.browser_download_url
    Expand-Archive -Path $a4kZip -DestinationPath $a4kOut -Force
    foreach ($s in @(
        "Anime4K_Clamp_Highlights.glsl",
        "Anime4K_Restore_CNN_M.glsl",
        "Anime4K_Restore_CNN_Soft_M.glsl",
        "Anime4K_Upscale_CNN_x2_M.glsl",
        "Anime4K_AutoDownscalePre_x2.glsl",
        "Anime4K_AutoDownscalePre_x4.glsl",
        "Anime4K_Upscale_CNN_x2_S.glsl"
    )) {
        $f = Get-ChildItem -Path $a4kOut -Filter $s -Recurse | Select-Object -First 1
        if ($f) { Copy-Item $f.FullName -Destination (Join-Path $ShadersDir $s) -Force }
    }

    # 3. Apply shared ModernX enhancements from installer/modernx_patches.json
    Write-Host "[3/6] Applying ModernX enhancements (live menu badges, keyboard nav & quality hook)..." -ForegroundColor Yellow
    Apply-ModernXPatches -MxPath (Join-Path $ScriptsDir "modernx.lua") -ManifestPath (Join-Path $RepoRoot "installer\modernx_patches.json") -Platform "windows"

    # 4. Copy mpv-notty configs, qol.lua, sub_helper.py & updater
    Write-Host "[4/6] Installing mpv-notty configs, theme, and QoL scripts..." -ForegroundColor Yellow
    Copy-Item "$RepoRoot\config\VERSION" (Join-Path $ConfigDir "VERSION") -Force
    Copy-Item "$RepoRoot\config\mpv.conf" (Join-Path $ConfigDir "mpv.conf") -Force
    Copy-Item "$RepoRoot\config\input.conf" (Join-Path $ConfigDir "input.conf") -Force
    Copy-Item "$RepoRoot\config\script-opts\*" $ScriptOptsDir -Force
    Copy-Item "$RepoRoot\config\scripts\qol.lua" (Join-Path $ScriptsDir "qol.lua") -Force
    Copy-Item "$RepoRoot\config\tools\sub_helper.py" (Join-Path $ToolsDir "sub_helper.py") -Force

    $instSub = Join-Path $InstallDir "installer"
    New-Item -ItemType Directory -Force -Path $instSub | Out-Null
    Copy-Item "$RepoRoot\installer\update-mpv.ps1" (Join-Path $instSub "update-mpv.ps1") -Force
    Copy-Item "$RepoRoot\installer\uninstall.ps1" (Join-Path $instSub "uninstall.ps1") -Force
    Copy-Item "$RepoRoot\installer\modernx_patches.json" (Join-Path $instSub "modernx_patches.json") -Force
    Copy-Item "$RepoRoot\launcher\mpv-launcher.cs" (Join-Path $instSub "mpv-launcher.cs") -Force

    if ($useHighQuality) {
        $mpvConfPath = Join-Path $ConfigDir "mpv.conf"
        $c = Get-Content $mpvConfPath -Raw
        $c = $c -replace "vo=gpu-next", "vo=gpu-next`nprofile=high-quality"
        Set-Content -Path $mpvConfPath -Value $c -Encoding UTF8
    }

    # 5. Compile transparent single-instance launcher locally using built-in Windows C# compiler
    Write-Host "[5/6] Compiling single-instance launcher (mpv-launcher.exe) from source..." -ForegroundColor Yellow
    $csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
    $launcherExe = Join-Path $InstallDir "mpv-launcher.exe"
    $iconPath = Join-Path $InstallDir "installer\mpv-icon.ico"
    $entryExe = Join-Path $InstallDir "mpv.exe"
    if (Test-Path $csc) {
        $iconArg = if (Test-Path $iconPath) { "/win32icon:`"$iconPath`"" } else { "" }
        & $csc /nologo /target:winexe /optimize+ $iconArg /out:"$launcherExe" (Join-Path $instSub "mpv-launcher.cs")
        if ($LASTEXITCODE -eq 0 -and (Test-Path $launcherExe)) {
            $entryExe = $launcherExe
        }
    }

    # 6. Mode-specific integration (Portable skips all system changes!)
    Write-Host "[6/6] Finalizing ($Mode mode)..." -ForegroundColor Yellow
    if ($Mode -eq "Portable") {
        Write-Host ""
        Write-Host "Portable install complete! Zero registry, PATH, or Start Menu changes were made." -ForegroundColor Green
        Write-Host "Run: $entryExe" -ForegroundColor Cyan
        Write-Host "To remove completely, simply delete: $InstallDir" -ForegroundColor DarkGray
    } else {
        # Add to User PATH
        $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
        if ($userPath -notlike "*$InstallDir*") {
            $newPath = if ([string]::IsNullOrWhiteSpace($userPath)) { $InstallDir } else { "$userPath;$InstallDir" }
            [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
        }

        # Create Start Menu shortcut
        $startMenu = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\mpv.lnk"
        $ws = New-Object -ComObject WScript.Shell
        $sc = $ws.CreateShortcut($startMenu)
        $sc.TargetPath = $entryExe
        $sc.WorkingDirectory = $InstallDir
        $sc.IconLocation = if (Test-Path $iconPath) { "$iconPath,0" } else { "$(Join-Path $InstallDir 'mpv.exe'),0" }
        $sc.Description = "mpv-notty media player"
        $sc.Save()

        if ($Mode -eq "DefaultPlayer") {
            Write-Host "Registering video formats under HKCU (no admin required)..." -ForegroundColor Cyan
            $classesRoot = "HKCU:\Software\Classes"
            $appKey      = "$classesRoot\Applications\mpv.exe"
            $capKey      = "HKCU:\Software\Clients\Media\mpv\Capabilities"
            $fileAssoc   = "$capKey\FileAssociations"
            $suppTypes   = "$appKey\SupportedTypes"
            $appPaths    = "HKCU:\Software\Microsoft\Windows\CurrentVersion\App Paths\mpv.exe"
            $regApps     = "HKCU:\Software\RegisteredApplications"
            $iconRef     = if (Test-Path $iconPath) { $iconPath } else { "$(Join-Path $InstallDir 'mpv.exe'),0" }

            function Ensure-Key($p) { if (-not (Test-Path $p)) { New-Item -Path $p -Force | Out-Null } }
            function Set-Verbs($k) {
                Ensure-Key "$k\shell"; Set-ItemProperty "$k\shell" "(Default)" "play"
                Ensure-Key "$k\shell\open"; Set-ItemProperty "$k\shell\open" "LegacyDisable" ""
                Ensure-Key "$k\shell\open\command"; Set-ItemProperty "$k\shell\open\command" "(Default)" "`"$entryExe`" -- `"%L`""
                Ensure-Key "$k\shell\play"; Set-ItemProperty "$k\shell\play" "(Default)" "&Play"
                Ensure-Key "$k\shell\play\command"; Set-ItemProperty "$k\shell\play\command" "(Default)" "`"$entryExe`" -- `"%L`""
            }

            Ensure-Key $appPaths; Set-ItemProperty $appPaths "(Default)" (Join-Path $InstallDir "mpv.exe")
            Ensure-Key $appKey; Set-ItemProperty $appKey "FriendlyAppName" "mpv"; Set-Verbs $appKey; Ensure-Key $suppTypes
            Ensure-Key "$classesRoot\SystemFileAssociations\video\OpenWithList\mpv.exe"
            Ensure-Key $capKey; Set-ItemProperty $capKey "ApplicationName" "mpv"; Set-ItemProperty $capKey "ApplicationDescription" "mpv-notty media player"
            Ensure-Key $fileAssoc; Ensure-Key $regApps; Set-ItemProperty $regApps "mpv" "Software\Clients\Media\mpv\Capabilities"

            foreach ($ext in @(".mkv",".mp4",".m4v",".webm",".avi",".mov",".wmv",".flv",".f4v",".ts",".m2ts",".mts",".mpg",".mpeg",".ogv",".ogm",".3gp",".3g2",".vob",".asf",".rmvb",".divx",".m3u",".m3u8")) {
                $progId = "io.mpv$ext"
                $pk = "$classesRoot\$progId"
                Ensure-Key $pk; Set-ItemProperty $pk "(Default)" "Video ($ext)"; Set-ItemProperty $pk "EditFlags" 65536 -Type DWord
                Ensure-Key "$pk\DefaultIcon"; Set-ItemProperty "$pk\DefaultIcon" "(Default)" $iconRef
                Set-Verbs $pk
                Ensure-Key "$classesRoot\$ext\OpenWithProgIds"; Set-ItemProperty "$classesRoot\$ext\OpenWithProgIds" $progId ""
                Set-ItemProperty $suppTypes $ext ""; Set-ItemProperty $fileAssoc $ext $progId
            }
            Start-Process "ms-settings:defaultapps?registeredAppUser=mpv"
            Write-Host "Opened Windows Default Apps -> click 'Set default' to confirm!" -ForegroundColor Green
        } else {
            Write-Host ""
            Write-Host "Installed cleanly without changing your default video player." -ForegroundColor Green
            Write-Host "Launch from Start Menu -> 'mpv' (or run 'mpv' in any terminal)." -ForegroundColor Cyan
        }
    }
} finally {
    Remove-Item -Path $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
}
