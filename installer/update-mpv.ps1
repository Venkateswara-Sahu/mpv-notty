# ==============================================================================
# update-mpv.ps1 — Cleanly updates shinchiro mpv (x86_64-v3) without touching configs
# ==============================================================================
$ErrorActionPreference = 'Stop'
$installDir = Split-Path -Parent $PSScriptRoot
$mpvExe = Join-Path $installDir "mpv.exe"
$headers = @{ "User-Agent" = "mpv-win-updater" }

Write-Host "Checking latest shinchiro mpv (x86_64-v3) release..." -ForegroundColor Cyan

# Wait briefly if mpv is still closing
for ($i = 0; $i -lt 10; $i++) {
    if (-not (Get-Process -Name "mpv" -ErrorAction SilentlyContinue)) { break }
    Start-Sleep -Milliseconds 300
}

$rel = Invoke-RestMethod -Uri "https://api.github.com/repos/shinchiro/mpv-winbuild-cmake/releases/latest" -Headers $headers
$asset = $rel.assets | Where-Object { $_.name -like "mpv-x86_64-v3-*.7z" } | Select-Object -First 1
if (-not $asset) { throw "Could not find mpv-x86_64-v3 asset in release $($rel.tag_name)." }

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
    Write-Host "mpv is already up to date! (Build $($rel.tag_name), git-$remoteHash)" -ForegroundColor Green
    Write-Host ""
    Read-Host "Press Enter to close"
    exit 0
}

Write-Host "Downloading $($asset.name)..." -ForegroundColor Yellow
$tmp7z = Join-Path $env:TEMP $asset.name
curl.exe -L --fail --progress-bar -o $tmp7z $asset.browser_download_url

Write-Host "Extracting into $installDir (configs in AppData\Roaming\mpv are untouched)..." -ForegroundColor Cyan
tar -xf $tmp7z -C $installDir
if ($LASTEXITCODE -ne 0) { throw "Extraction failed with exit code $LASTEXITCODE" }
Remove-Item -Path $tmp7z -Force -ErrorAction SilentlyContinue

Write-Host ""
Write-Host "Updated successfully!" -ForegroundColor Green
& $mpvExe --version | Select-Object -First 2
Write-Host ""
Read-Host "Press Enter to close"
