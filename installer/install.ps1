<#
.SYNOPSIS
  mpv-notty installer for Windows 10/11 (x64) — Zero binaries committed to git.
  Downloads official upstream releases (shinchiro mpv, ModernX, thumbfast, autoload,
  Anime4K Fast, mpv-menu-plugin), compiles mpv-launcher.cs locally, and installs cleanly.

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

    # 2. Download upstream scripts, UI, icons & Anime4K Fast shaders
    Write-Host "[2/6] Downloading ModernX UI, thumbfast, autoload, Anime4K Fast & mpv-menu-plugin..." -ForegroundColor Yellow

    # ModernX (Desuka fork) + flag-assets + Fluent icons
    $desukaBase = "https://raw.githubusercontent.com/AlwaysBorderRadius/mpv-desuka/main/portable_config"
    curl.exe -L --fail --silent --show-error -o (Join-Path $ScriptsDir "modernx.lua") "$desukaBase/scripts/modernx.lua"
    curl.exe -L --fail --silent --show-error -o (Join-Path $ScriptsDir "flag-assets.lua") "$desukaBase/scripts/flag-assets.lua"
    curl.exe -L --fail --silent --show-error -o (Join-Path $FontsDir "fluent-system-icons.ttf") "$desukaBase/fonts/fluent-system-icons.ttf"

    # thumbfast + autoload
    curl.exe -L --fail --silent --show-error -o (Join-Path $ScriptsDir "thumbfast.lua") "https://raw.githubusercontent.com/po5/thumbfast/master/thumbfast.lua"
    curl.exe -L --fail --silent --show-error -o (Join-Path $ScriptsDir "autoload.lua") "https://raw.githubusercontent.com/mpv-player/mpv/master/TOOLS/lua/autoload.lua"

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

    # 3. Patch ModernX cleanly (strip #@state tags, wire screenshot button, add arrow-key menu nav)
    Write-Host "[3/6] Applying clean ModernX enhancements (keyboard nav & menu integration)..." -ForegroundColor Yellow
    $mxPath = Join-Path $ScriptsDir "modernx.lua"
    $mxText = [System.IO.File]::ReadAllText($mxPath, [System.Text.Encoding]::UTF8)

    $mxText = $mxText.Replace(
        'local menupath = rest:sub(mi + 6):match("^%s*(.-)%s*$")',
        'local menupath = rest:sub(mi + 6):gsub("%s*#.*$", ""):match("^%s*(.-)%s*$")'
    )
    $oldShot = @'
    ne.eventresponder["mbtn_left_up"] = function()
        mp.commandv("script-message-to", "custom_screenshot_folder", "custom_screenshot_folder-shot", user_opts.screenshot_flag) -- >>> EDIT Desuka <<< -- numbered via script, never collides
    end
'@
    $newShot = @'
    ne.eventresponder["mbtn_left_up"] = function()
        mp.commandv("script-binding", "qol/screenshot")
    end
    ne.eventresponder["mbtn_right_up"] = function()
        mp.commandv("script-binding", "qol/screenshot-video")
    end
'@
    $mxText = $mxText.Replace($oldShot.Replace("`r`n", "`n"), $newShot.Replace("`r`n", "`n"))
    $mxText = $mxText.Replace($oldShot, $newShot)

    $oldAdvOpen = @'
function adv_menu_show(node, header, parent, trail, offset)
    local items, width = adv_menu_level(node, parent, header)
    if #items == 0 or (#items == 1 and items[1].back) then -- degenerate level: keep current menu
        show_toast(texts.na or "Not available", "warn", "modernx-menu")
        return false
    end
    state.adv_menu = { header = header, items = items, width = width, offset = offset or 0,
        pressed = nil, born = mp.get_time(), node = node, parent = parent, trail = trail or {} }
    state.adv_menu_fading = nil -- a fresh open replaces any closing fade
    reset_timeout()
    show_osc()
    request_tick()
    return true
end

function open_adv_menu()
    adv_menu_anchor_el = nil -- >>> EDIT Desuka <<< -- classic menu uses menu_btn below
    close_track_menu()
    local tree = adv_menu_tree()
    if #tree.order == 0 then -- input.conf missing/unreadable: say so instead of looking dead
        show_toast(texts.na or "Not available", "warn", "modernx-menu")
        return
    end
    if adv_menu_show(tree, texts.menu or "Menu", nil, {}) then
        mp.add_forced_key_binding("ESC", "modernx-adv-menu-close", close_adv_menu)
    end
end

function close_adv_menu()
    if state.adv_menu == nil then adv_menu_anchor_el = nil return end -- >>> EDIT Desuka <<< -- keep anchor until the fade snapshot is taken
    if user_opts.track_menu_animation and state.osc_visible then
        -- Closing fade snapshot; render_adv_menu() only runs while the OSC
        -- is visible, so skip it when already hidden (nothing to paint over).
        local g = adv_menu_geometry()
        if g then state.adv_menu_fading = { m = state.adv_menu, g = g, t0 = mp.get_time(), above = (adv_menu_anchor_el ~= nil) } end -- >>> EDIT Desuka <<< -- fade sinks toward its own button
    else
        state.adv_menu_fading = nil
    end
    state.adv_menu = nil
    adv_menu_anchor_el = nil -- >>> EDIT Desuka <<< -- drop shader anchor with the menu
    mp.remove_key_binding("modernx-adv-menu-close")
    request_tick()
end
'@

    $newAdvOpen = @'
function adv_menu_nav_bind()
    mp.add_forced_key_binding("ESC", "modernx-adv-menu-close", close_adv_menu)
    mp.add_forced_key_binding("UP", "modernx-adv-menu-up", function() adv_menu_move(-1) end, { repeatable = true })
    mp.add_forced_key_binding("DOWN", "modernx-adv-menu-down", function() adv_menu_move(1) end, { repeatable = true })
    mp.add_forced_key_binding("ENTER", "modernx-adv-menu-enter", function()
        local m = state.adv_menu
        if m and m.selected and m.items[m.selected] then adv_menu_run(m.items[m.selected]) end
    end)
    mp.add_forced_key_binding("KP_ENTER", "modernx-adv-menu-kp-enter", function()
        local m = state.adv_menu
        if m and m.selected and m.items[m.selected] then adv_menu_run(m.items[m.selected]) end
    end)
    mp.add_forced_key_binding("RIGHT", "modernx-adv-menu-right", function()
        local m = state.adv_menu
        if m and m.selected and m.items[m.selected] and m.items[m.selected].group then
            adv_menu_drill(m.items[m.selected].group)
        end
    end)
    mp.add_forced_key_binding("LEFT", "modernx-adv-menu-left", function()
        local m = state.adv_menu
        if m and #m.trail > 0 then adv_menu_back() else close_adv_menu() end
    end)
    mp.add_forced_key_binding("BS", "modernx-adv-menu-bs", function()
        local m = state.adv_menu
        if m and #m.trail > 0 then adv_menu_back() else close_adv_menu() end
    end)
end

function adv_menu_nav_unbind()
    for _, name in ipairs({
        "modernx-adv-menu-close", "modernx-adv-menu-up", "modernx-adv-menu-down",
        "modernx-adv-menu-enter", "modernx-adv-menu-kp-enter",
        "modernx-adv-menu-right", "modernx-adv-menu-left", "modernx-adv-menu-bs",
    }) do
        mp.remove_key_binding(name)
    end
end

function adv_menu_move(delta)
    local m = state.adv_menu
    if not m or #m.items == 0 then return end
    local n = #m.items
    local idx = m.selected or (delta > 0 and 0 or (n + 1))
    for _ = 1, n do
        idx = idx + delta
        if idx < 1 then idx = n elseif idx > n then idx = 1 end
        if m.items[idx] and not m.items[idx].sep then
            m.selected = idx
            local max_rows = math.max(3, math.floor(user_opts.track_menu_max_rows or 8))
            if idx <= m.offset then m.offset = idx - 1
            elseif idx > m.offset + max_rows then m.offset = idx - max_rows end
            reset_timeout()
            request_tick()
            return
        end
    end
end

function adv_menu_show(node, header, parent, trail, offset)
    local items, width = adv_menu_level(node, parent, header)
    if #items == 0 or (#items == 1 and items[1].back) then
        show_toast(texts.na or "Not available", "warn", "modernx-menu")
        return false
    end
    local first_sel = nil
    for i, it in ipairs(items) do
        if it and not it.sep then first_sel = i break end
    end
    state.adv_menu = { header = header, items = items, width = width, offset = offset or 0,
        selected = first_sel, pressed = nil, born = mp.get_time(), node = node, parent = parent, trail = trail or {} }
    state.adv_menu_fading = nil
    adv_menu_nav_bind()
    reset_timeout()
    show_osc()
    request_tick()
    return true
end

function open_adv_menu()
    adv_menu_anchor_el = nil
    close_track_menu()
    local tree = adv_menu_tree()
    if #tree.order == 0 then
        show_toast(texts.na or "Not available", "warn", "modernx-menu")
        return
    end
    adv_menu_show(tree, texts.menu or "Menu", nil, {})
end

function close_adv_menu()
    if state.adv_menu == nil then adv_menu_anchor_el = nil return end
    if user_opts.track_menu_animation and state.osc_visible then
        local g = adv_menu_geometry()
        if g then state.adv_menu_fading = { m = state.adv_menu, g = g, t0 = mp.get_time(), above = (adv_menu_anchor_el ~= nil) } end
    else
        state.adv_menu_fading = nil
    end
    state.adv_menu = nil
    adv_menu_anchor_el = nil
    adv_menu_nav_unbind()
    request_tick()
end
'@

    # Normalize line endings before patching
    $mxNorm = $mxText.Replace("`r`n", "`n")

    $oldCharAdv = @'
    [8250] = 4.7, [8725] = 2.6,
}

-- average latin advance, for codepoints the table does not cover
'@
    $newCharAdv = @'
    [8250] = 4.7, [8725] = 2.6,
}

-- Per-character advances of Inter at \fs20 in playres units (measured with libass.so.9);
-- stored on CHAR_ADVANCE to avoid adding a top-level local (Lua 5.1 200-local limit).
CHAR_ADVANCE.inter = {
    [32] = 4.69, [33] = 4.77, [34] = 7.74, [35] = 10.47, [36] = 10.63, [37] = 16.25,
    [38] = 10.63, [39] = 4.93, [40] = 6.02, [41] = 6.02, [42] = 10.63, [43] = 10.94,
    [44] = 4.77, [45] = 7.58, [46] = 4.77, [47] = 5.94, [48] = 10.39, [49] = 6.72,
    [50] = 10.08, [51] = 10.24, [52] = 10.71, [53] = 9.85, [54] = 10.24, [55] = 9.38,
    [56] = 10.24, [57] = 10.24, [58] = 4.77, [59] = 5, [60] = 10.94, [61] = 10.94,
    [62] = 10.94, [63] = 8.44, [64] = 15.94, [65] = 11.41, [66] = 10.78, [67] = 12.11,
    [68] = 11.96, [69] = 9.93, [70] = 9.77, [71] = 12.35, [72] = 12.27, [73] = 4.46,
    [74] = 9.46, [75] = 11.1, [76] = 9.38, [77] = 14.93, [78] = 12.43, [79] = 12.66,
    [80] = 10.55, [81] = 12.66, [82] = 10.63, [83] = 10.63, [84] = 10.71, [85] = 12.27,
    [86] = 11.41, [87] = 16.25, [88] = 11.25, [89] = 11.25, [90] = 10.39, [91] = 6.02,
    [92] = 5.94, [93] = 6.02, [94] = 7.82, [95] = 7.5, [96] = 5.32, [97] = 9.3,
    [98] = 10.16, [99] = 9.46, [100] = 10.16, [101] = 9.61, [102] = 6.1, [103] = 10.16,
    [104] = 9.77, [105] = 3.99, [106] = 3.99, [107] = 9.07, [108] = 3.99, [109] = 14.46,
    [110] = 9.77, [111] = 9.93, [112] = 10.16, [113] = 10.16, [114] = 6.25, [115] = 8.75,
    [116] = 5.39, [117] = 9.77, [118] = 9.3, [119] = 13.52, [120] = 9.07, [121] = 9.3,
    [122] = 9.14, [123] = 7.03, [124] = 5.47, [125] = 7.03, [126] = 10.94, [160] = 4.69,
    [161] = 4.77, [171] = 9.61, [173] = 0, [183] = 4.77, [187] = 9.61, [191] = 8.44,
    [193] = 11.41, [199] = 12.11, [201] = 9.93, [205] = 4.46, [209] = 12.43, [211] = 12.66,
    [214] = 12.66, [218] = 12.27, [220] = 12.27, [223] = 10.16, [224] = 9.3, [225] = 9.3,
    [226] = 9.3, [228] = 9.3, [229] = 9.3, [231] = 9.46, [232] = 9.61, [233] = 9.61,
    [234] = 9.61, [235] = 9.61, [236] = 3.99, [237] = 3.99, [238] = 3.99, [241] = 9.77,
    [242] = 9.93, [243] = 9.93, [244] = 9.93, [246] = 9.93, [249] = 9.77, [250] = 9.77,
    [251] = 9.77, [252] = 9.77, [8199] = 10.71, [8201] = 2.97, [8211] = 8.28, [8212] = 16.57,
    [8216] = 4.3, [8217] = 4.3, [8220] = 7.27, [8221] = 7.27, [8230] = 14.3, [8249] = 6.33,
    [8250] = 6.33, [8725] = 5.78,
}

-- average latin advance, for codepoints the table does not cover
'@
    $oldCharNorm = $oldCharAdv.Replace("`r`n", "`n")
    $newCharNorm = $newCharAdv.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldCharNorm)) {
        $mxNorm = $mxNorm.Replace($oldCharNorm, $newCharNorm)
    }

    $oldTextWidth = @'
-- width of str in playres units at the given font size
local function text_width(str, fontsize)
    local fs = fontsize or user_opts.time_font_size or ADVANCE_FS
    local total = 0
    for _, code in ipairs(utf8_codepoints(str)) do
        total = total + (MSG_ADVANCE[code] or CHAR_ADVANCE[code] or ADVANCE_FALLBACK)
    end
    return total * (fs / ADVANCE_FS)
end
'@
    $newTextWidth = @'
-- width of str in playres units at the given font size (font-aware for Inter / non-Segoe fonts)
local function text_width(str, fontsize)
    local fs = fontsize or user_opts.time_font_size or ADVANCE_FS
    local font = tostring(user_opts.font or ""):lower()
    local is_inter = font:find("inter", 1, true) ~= nil
    local is_segoe = font:find("segoe", 1, true) ~= nil
    local tbl = is_inter and CHAR_ADVANCE.inter or CHAR_ADVANCE
    local fallback = is_inter and 10.0 or ADVANCE_FALLBACK
    local scale = is_inter and 1.02 or (is_segoe and 1.0 or 1.24)
    local total = 0
    for _, code in ipairs(utf8_codepoints(str)) do
        total = total + (MSG_ADVANCE[code] or tbl[code] or fallback)
    end
    return total * (fs / ADVANCE_FS) * scale
end
'@
    $oldTWNorm = $oldTextWidth.Replace("`r`n", "`n")
    $newTWNorm = $newTextWidth.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldTWNorm)) {
        $mxNorm = $mxNorm.Replace($oldTWNorm, $newTWNorm)
    }

    $oldToastGeom = @'
    local fontsize = tonumber(user_opts.toast_font_size) or 20
    local gap = tonumber(user_opts.track_flag_gap) or 2
    local cap = tonumber(user_opts.toast_max_width) or 900
    -- flag row (track cycle): head + vector flag + tail, centered.
    -- An empty head still counts (rows no longer carry markers/numbers).
    local asset, flag_w, flag_h = nil, 0, 0
    if state.toast_flag_lang and state.toast_head ~= nil then
        asset, flag_w, flag_h = get_flag_geometry(state.toast_flag_lang)
        if not asset then
            asset, flag_w, flag_h = nil, 0, 0
        end
    end
    local pad_x = tonumber(user_opts.toast_pad_x)
    if pad_x == nil or pad_x < 0 then pad_x = 22 end
    local pad_y = tonumber(user_opts.toast_pad_y)
    if pad_y == nil or pad_y < 0 then pad_y = 12 end
    local text_dy = tonumber(user_opts.toast_text_dy) or 0
    local pad_b = tonumber(user_opts.toast_pad_bottom)
    if pad_b == nil or pad_b < 0 then pad_b = 0 end
    local bar_len = tonumber(user_opts.toast_bar_length)
    if bar_len == nil or bar_len < 0 or bar_len > 1 then bar_len = 1 end
    local content_max = cap - pad_x * 2 - 10
    local pill_w, pill_h, head_w, tail_w, head_gap
    local content_w, content_h = 0, 0
    local lines = nil
    if asset then
        head_w = toast_measure(state.toast_head, fontsize)
        head_gap = ((head_w or 0) > 0) and gap or 0 -- >>> EDIT Desuka <<< -- function scope: also used by the paint block below
        if state.toast_tail then
            local budget = content_max - head_w - head_gap - flag_w - gap
            if toast_measure(state.toast_tail, fontsize) > budget then
                if budget > 30 then
                    state.toast_tail = truncate_to_fit(state.toast_tail, budget, fontsize)
                else
                    state.toast_tail = nil
                end
            end
            tail_w = state.toast_tail and toast_measure(state.toast_tail, fontsize) or 0
        else
            tail_w = 0
        end
        local total = head_w + head_gap + flag_w
        if state.toast_tail then total = total + gap + tail_w end
        pill_w = math.min(total + pad_x * 2 + 10, cap)
        pill_h = math.max(fontsize * 1.35, flag_h) + pad_y * 2 + pad_b
        content_w, content_h = total, math.max(fontsize * 1.35, flag_h)
    else
        lines = {}
        for line in (state.toast_text .. "\\N"):gmatch("(.-)\\N") do lines[#lines + 1] = line end
        if #lines == 0 then return end
        for i, line in ipairs(lines) do
            lines[i] = truncate_to_fit(line, content_max - 12, fontsize)
        end
        local maxw = 0
        for _, line in ipairs(lines) do
            local w = toast_measure(line, fontsize)
            if w > maxw then maxw = w end
        end
        pill_w = maxw + pad_x * 2 + 10
        pill_h = #lines * fontsize * 1.35 + pad_y * 2 + pad_b
        content_w, content_h = maxw, #lines * fontsize * 1.35
    end
    -- fixed position: top-left | top-center | top-right, never moves with the OSC
    local pos = user_opts.toast_position or "top-center"
    local side = tonumber(user_opts.toast_side_margin) or 25
    local cy = (tonumber(user_opts.toast_top_margin) or 80)
    local cx = osc_param.playresx / 2
    if pos == "top-left" then
        cx = side + pill_w / 2
    elseif pos == "top-right" then
        cx = osc_param.playresx - side - pill_w / 2
    end
    -- keep the pill on screen (narrow/portrait video, wide pill)
    cx = math.min(math.max(cx, pill_w / 2), math.max(pill_w / 2, osc_param.playresx - pill_w / 2))
    -- top-anchored: the top edge stays at the margin, the pill grows downward
    local y0 = cy + slide -- >>> EDIT Desuka <<< -- entrance rise: start below, settle at rest position
    local y1 = y0 + pill_h
    -- text (and bar) vertical center, optical nudge included
    local tcy = y0 + pill_h / 2 + text_dy
    local x0 = cx - pill_w / 2
    local x1 = cx + pill_w / 2
    if not asset then x1 = x1 - 10 end -- balance the text shift (plain only)
'@
    $newToastGeom = @'
    local fontsize = tonumber(user_opts.toast_font_size) or 20
    local gap = tonumber(user_opts.track_flag_gap) or 2
    local pos = user_opts.toast_position or "top-center"
    local side = tonumber(user_opts.toast_side_margin) or 25
    local bar_pos = user_opts.toast_bar_position
    if bar_pos ~= "left" and bar_pos ~= "top" and bar_pos ~= "bottom" then
        bar_pos = (pos == "top-center") and "top" or "left"
    end
    local bar_w = tonumber(user_opts.toast_bar_width) or 4
    if bar_w <= 0 then bar_w = 4 end
    local cap = tonumber(user_opts.toast_max_width) or 900
    if osc_param.playresx and osc_param.playresx > 0 then
        cap = math.min(cap, math.max(160, osc_param.playresx - side * 2))
    end
    -- flag row (track cycle): head + vector flag + tail, centered.
    -- An empty head still counts (rows no longer carry markers/numbers).
    local asset, flag_w, flag_h = nil, 0, 0
    if state.toast_flag_lang and state.toast_head ~= nil then
        asset, flag_w, flag_h = get_flag_geometry(state.toast_flag_lang)
        if not asset then
            asset, flag_w, flag_h = nil, 0, 0
        end
    end
    local pad_x = tonumber(user_opts.toast_pad_x)
    if pad_x == nil or pad_x < 0 then pad_x = 22 end
    local pad_y = tonumber(user_opts.toast_pad_y)
    if pad_y == nil or pad_y < 0 then pad_y = 12 end
    local text_dy = tonumber(user_opts.toast_text_dy) or 0
    local pad_b = tonumber(user_opts.toast_pad_bottom)
    if pad_b == nil or pad_b < 0 then pad_b = 0 end
    local bar_len = tonumber(user_opts.toast_bar_length)
    if bar_len == nil or bar_len < 0 or bar_len > 1 then bar_len = 1 end
    local left_inset = (bar_pos == "left")
        and math.max(pad_x, math.floor(pad_x / 2) + bar_w + 10)
        or pad_x
    local right_inset = pad_x
    local content_max = math.max(40, cap - left_inset - right_inset)
    local pill_w, pill_h, head_w, tail_w, head_gap
    local content_w, content_h = 0, 0
    local lines = nil
    if asset then
        head_w = toast_measure(state.toast_head, fontsize)
        head_gap = ((head_w or 0) > 0) and gap or 0 -- >>> EDIT Desuka <<< -- function scope: also used by the paint block below
        if state.toast_tail then
            local budget = content_max - head_w - head_gap - flag_w - gap
            if toast_measure(state.toast_tail, fontsize) > budget then
                if budget > 30 then
                    state.toast_tail = truncate_to_fit(state.toast_tail, budget, fontsize)
                else
                    state.toast_tail = nil
                end
            end
            tail_w = state.toast_tail and toast_measure(state.toast_tail, fontsize) or 0
        else
            tail_w = 0
        end
        local total = head_w + head_gap + flag_w
        if state.toast_tail then total = total + gap + tail_w end
        pill_w = math.min(total + left_inset + right_inset, cap)
        pill_h = math.max(fontsize * 1.35, flag_h) + pad_y * 2 + pad_b
        content_w, content_h = total, math.max(fontsize * 1.35, flag_h)
    else
        lines = {}
        for line in (state.toast_text .. "\\N"):gmatch("(.-)\\N") do lines[#lines + 1] = line end
        if #lines == 0 then return end
        for i, line in ipairs(lines) do
            lines[i] = truncate_to_fit(line, content_max, fontsize)
        end
        local maxw = 0
        for _, line in ipairs(lines) do
            local w = toast_measure(line, fontsize)
            if w > maxw then maxw = w end
        end
        pill_w = math.min(maxw + left_inset + right_inset, cap)
        pill_h = #lines * fontsize * 1.35 + pad_y * 2 + pad_b
        content_w, content_h = maxw, #lines * fontsize * 1.35
    end
    -- fixed position: top-left | top-center | top-right, never moves with the OSC
    local cy = (tonumber(user_opts.toast_top_margin) or 80)
    local cx = osc_param.playresx / 2
    if pos == "top-left" then
        cx = side + pill_w / 2
    elseif pos == "top-right" then
        cx = osc_param.playresx - side - pill_w / 2
    end
    -- keep the pill on screen (narrow/portrait video, wide pill)
    cx = math.min(math.max(cx, pill_w / 2), math.max(pill_w / 2, osc_param.playresx - pill_w / 2))
    -- top-anchored: the top edge stays at the margin, the pill grows downward
    local y0 = cy + slide -- >>> EDIT Desuka <<< -- entrance rise: start below, settle at rest position
    local y1 = y0 + pill_h
    -- text (and bar) vertical center, optical nudge included
    local tcy = y0 + pill_h / 2 + text_dy
    local x0 = cx - pill_w / 2
    local x1 = cx + pill_w / 2
'@
    $oldTGNorm = $oldToastGeom.Replace("`r`n", "`n")
    $newTGNorm = $newToastGeom.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldTGNorm)) {
        $mxNorm = $mxNorm.Replace($oldTGNorm, $newTGNorm)
    }

    $oldToastBar = @'
    local function render_toast_bar()
    -- accent bar: auto = left on corners, top when centered.
    -- The bar belongs to the pill (box-anchored); the text moves freely
    -- with text_dy. That decouples both: nudge the text, bar stays put.
    local bar_pos = user_opts.toast_bar_position
    if bar_pos ~= "left" and bar_pos ~= "top" and bar_pos ~= "bottom" then
        bar_pos = (pos == "top-center") and "top" or "left"
    end
    local bar_w = tonumber(user_opts.toast_bar_width) or 4
    if bar_w <= 0 then bar_w = 4 end
    local bar_col
    if user_opts.toast_bg_border_kind_colors then
        bar_col = kind_col
    else
        bar_col = sanitize_hex_color(user_opts.toast_bar_color or "", "")
        if bar_col == "" then bar_col = kind_col end
    end
    local bar_gap = tonumber(user_opts.toast_bar_gap)
    -- only -1 (or invalid) means auto; other negatives push past the edge
    if bar_gap == nil or bar_gap == -1 then
        bar_gap = math.max(0, pad_y / 2 - bar_w / 2)
    end
    ass:new_event()
    ass:pos(0, 0)
    ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. osc_color_convert(bar_col) .. "&\\alpha&H" .. fade_aa .. "&}")
    ass:draw_start()
    -- plain pills are shortened by 10px (x1-10): center on the visual middle.
    -- flag pills keep full width, centered on cx.
    local vcx = asset and cx or (cx - 5)
    if bar_pos == "top" or bar_pos == "bottom" then
        local bw = content_w * bar_len
        local bx0, bx1 = vcx - bw / 2, vcx + bw / 2
        local by0, by1
        if bar_pos == "top" then
            by0, by1 = y0 + bar_gap, y0 + bar_gap + bar_w
        else
            by0, by1 = y1 - bar_gap - bar_w, y1 - bar_gap
        end
        ass:round_rect_cw(bx0, by0, bx1, by1, 2)
    else
        local bar_h = content_h * bar_len
        local bar_x = x0 + pad_x / 2
        local bar_cy = (y0 + y1) / 2 -- >>> EDIT Desuka <<< -- pill center, no text nudge
        ass:round_rect_cw(bar_x, bar_cy - bar_h / 2, bar_x + bar_w, bar_cy + bar_h / 2, 2)
    end
    ass:draw_stop()
    end
    -- <<< CUSTOM Desuka >>>
    if asset then
        local total = head_w + head_gap + flag_w
        if state.toast_tail then total = total + gap + tail_w end
        local sx = cx - total / 2
        -- head (skipped when empty: flag leads)
        if (state.toast_head or "") ~= "" then
            ass:new_event()
            ass:pos(sx + head_w / 2, tcy)
            ass:an(5)
            ass:append(text_style .. (state.toast_head or ""))
        end
        -- flag (an=7 top-left, vertically centered)
        local flag_ass = render_flag_geometry(asset, sx + head_w + head_gap, tcy - flag_h / 2, fade_aa)
        if flag_ass then
            ass:new_event()
            ass:merge(flag_ass)
        end
        -- tail
        if state.toast_tail then
            ass:new_event()
            ass:pos(sx + head_w + head_gap + flag_w + gap + tail_w / 2, tcy)
            ass:an(5)
            ass:append(text_style .. state.toast_tail)
        end
        render_toast_bar()
        return
    end
    render_toast_bar()
    -- text: single line centered (tight pill); multiline left-aligned, normal paragraph
    local body = table.concat(lines, "\\N")
    ass:new_event()
    if #lines > 1 then -- >>> EDIT Desuka <<< -- paragraphs read left-aligned, single lines unchanged
        ass:pos(x0 + pad_x, tcy)
        ass:an(4)
    else
        ass:pos(cx - 2, tcy)
        ass:an(5)
    end
'@
    $newToastBar = @'
    local function render_toast_bar()
    -- accent bar: auto = left on corners, top when centered.
    -- The bar belongs to the pill (box-anchored); the text moves freely
    -- with text_dy. That decouples both: nudge the text, bar stays put.
    local bar_col
    if user_opts.toast_bg_border_kind_colors then
        bar_col = kind_col
    else
        bar_col = sanitize_hex_color(user_opts.toast_bar_color or "", "")
        if bar_col == "" then bar_col = kind_col end
    end
    local bar_gap = tonumber(user_opts.toast_bar_gap)
    -- only -1 (or invalid) means auto; other negatives push past the edge
    if bar_gap == nil or bar_gap == -1 then
        bar_gap = math.max(0, pad_y / 2 - bar_w / 2)
    end
    ass:new_event()
    ass:pos(0, 0)
    ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. osc_color_convert(bar_col) .. "&\\alpha&H" .. fade_aa .. "&}")
    ass:draw_start()
    local vcx = cx
    if bar_pos == "top" or bar_pos == "bottom" then
        local bw = content_w * bar_len
        local bx0, bx1 = vcx - bw / 2, vcx + bw / 2
        local by0, by1
        if bar_pos == "top" then
            by0, by1 = y0 + bar_gap, y0 + bar_gap + bar_w
        else
            by0, by1 = y1 - bar_gap - bar_w, y1 - bar_gap
        end
        ass:round_rect_cw(bx0, by0, bx1, by1, 2)
    else
        local bar_h = content_h * bar_len
        local bar_x = x0 + math.floor(pad_x / 2)
        local bar_cy = (y0 + y1) / 2 -- >>> EDIT Desuka <<< -- pill center, no text nudge
        ass:round_rect_cw(bar_x, bar_cy - bar_h / 2, bar_x + bar_w, bar_cy + bar_h / 2, 2)
    end
    ass:draw_stop()
    end
    -- <<< CUSTOM Desuka >>>
    if asset then
        local total = head_w + head_gap + flag_w
        if state.toast_tail then total = total + gap + tail_w end
        local sx = (bar_pos == "left") and (x0 + left_inset) or (cx - total / 2)
        -- head (skipped when empty: flag leads)
        if (state.toast_head or "") ~= "" then
            ass:new_event()
            ass:pos(sx + head_w / 2, tcy)
            ass:an(5)
            ass:append(text_style .. (state.toast_head or ""))
        end
        -- flag (an=7 top-left, vertically centered)
        local flag_ass = render_flag_geometry(asset, sx + head_w + head_gap, tcy - flag_h / 2, fade_aa)
        if flag_ass then
            ass:new_event()
            ass:merge(flag_ass)
        end
        -- tail
        if state.toast_tail then
            ass:new_event()
            ass:pos(sx + head_w + head_gap + flag_w + gap + tail_w / 2, tcy)
            ass:an(5)
            ass:append(text_style .. state.toast_tail)
        end
        render_toast_bar()
        return
    end
    render_toast_bar()
    -- text: left-bar & multiline toasts left-align (\an4) past the accent bar so text
    -- can never overlap the bar or left edge; top/bottom-bar single lines stay centered.
    local body = table.concat(lines, "\\N")
    ass:new_event()
    if #lines > 1 or bar_pos == "left" then
        ass:pos(x0 + left_inset, tcy)
        ass:an(4)
    else
        ass:pos(cx, tcy)
        ass:an(5)
    end
'@
    $oldTBNorm = $oldToastBar.Replace("`r`n", "`n")
    $newTBNorm = $newToastBar.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldTBNorm)) {
        $mxNorm = $mxNorm.Replace($oldTBNorm, $newTBNorm)
    }

    $oldTrackPad = @'
    local pad_x, pad_y = 12, 8
    local header_h = fontsize * 1.2
    local total = #m.items
    local visible = math.min(total, max_rows)
    local scrollable = total > max_rows
    -- >>> CUSTOM Desuka <<<
    -- Scrollbar air: rows end sb_gap before the bar, the bar sits sb_right
    -- from the right edge (mirrors the rows' left inset), and the first
    -- row clears the header separator by top_gap.
    local sb_w, sb_right, sb_gap, top_gap = 6, 3, 0, 6
'@
    $newTrackPad = @'
    local pad_x, pad_y = 14, 8
    local header_h = fontsize * 1.2
    local total = #m.items
    local visible = math.min(total, max_rows)
    local scrollable = total > max_rows
    -- >>> CUSTOM Desuka <<<
    -- Scrollbar air: rows end sb_gap before the bar, the bar sits sb_right
    -- from the right edge (mirrors the rows' left inset), and the first
    -- row clears the header separator by top_gap.
    local sb_w, sb_right, sb_gap, top_gap = 6, 3, 4, 6
'@
    $oldTPNorm = $oldTrackPad.Replace("`r`n", "`n")
    $newTPNorm = $newTrackPad.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldTPNorm)) {
        $mxNorm = $mxNorm.Replace($oldTPNorm, $newTPNorm)
    }

    $oldAdvPad = @'
    local pad_x, pad_y = 12, 8
    local header_h = fontsize * 1.2
    local total = #m.items
    local visible = math.min(total, max_rows)
    local scrollable = total > max_rows
    local sb_w, sb_right, sb_gap, top_gap = 6, 3, 0, 6
'@
    $newAdvPad = @'
    local pad_x, pad_y = 14, 8
    local header_h = fontsize * 1.2
    local total = #m.items
    local visible = math.min(total, max_rows)
    local scrollable = total > max_rows
    local sb_w, sb_right, sb_gap, top_gap = 6, 3, 4, 6
'@
    $oldAPNorm = $oldAdvPad.Replace("`r`n", "`n")
    $newAPNorm = $newAdvPad.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldAPNorm)) {
        $mxNorm = $mxNorm.Replace($oldAPNorm, $newAPNorm)
    }

    $oldNorm = $oldAdvOpen.Replace("`r`n", "`n")
    $newNorm = $newAdvOpen.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldNorm)) {
        $mxNorm = $mxNorm.Replace($oldNorm, $newNorm)
    }

    $oldAdvHover = @'
                local hovered = mx >= r.x0 and mx <= r.x1 and my >= r.y0 and my <= r.y1
                local pressed = (m.pressed == r.index) and hovered
                if pressed then
                    ass:new_event()
                    ass:pos(0, 0)
                    ass:an(7)
                    ass:append("{\\blur0\\bord0\\1c&H" .. osc_color_convert(user_opts.seekbarfg_color) .. "\\alpha&H" .. fa .. "&}")
                    ass:draw_start()
                    ass:round_rect_cw(r.x0 + 3, r.y0 + dy + 1, r.x1 - 3, r.y1 + dy - 1,
                        math.max(0, math.min(row_r, (r.y1 - r.y0) / 2 - 1)))
                    ass:draw_stop()
                elseif hovered then
                    ass:new_event()
                    ass:pos(0, 0)
                    ass:an(7)
                    ass:append("{\\blur0\\bord0\\1c&H3A3A3A&\\alpha&H" .. fa .. "&}")
                    ass:draw_start()
                    ass:round_rect_cw(r.x0 + 3, r.y0 + dy + 1, r.x1 - 3, r.y1 + dy - 1,
                        math.max(0, math.min(row_r, (r.y1 - r.y0) / 2 - 1)))
                    ass:draw_stop()
                end
'@
    $newAdvHover = @'
                local hovered = mx >= r.x0 and mx <= r.x1 and my >= r.y0 and my <= r.y1
                if hovered then m.selected = r.index end
                local kb_sel = allow_hover and (m.selected == r.index)
                local pressed = (m.pressed == r.index) and hovered
                if pressed then
                    ass:new_event()
                    ass:pos(0, 0)
                    ass:an(7)
                    ass:append("{\\blur0\\bord0\\1c&H" .. osc_color_convert(user_opts.seekbarfg_color) .. "\\alpha&H" .. fa .. "&}")
                    ass:draw_start()
                    ass:round_rect_cw(r.x0 + 3, r.y0 + dy + 1, r.x1 - 3, r.y1 + dy - 1,
                        math.max(0, math.min(row_r, (r.y1 - r.y0) / 2 - 1)))
                    ass:draw_stop()
                elseif hovered or kb_sel then
                    ass:new_event()
                    ass:pos(0, 0)
                    ass:an(7)
                    ass:append("{\\blur0\\bord0\\1c&H" .. (hovered and "2E2E38" or osc_color_convert(user_opts.seekbarfg_color)) .. "\\alpha&H" .. (hovered and fa or string.format("%02X", math.floor((1 - 0.32 * fade) * 255 + 0.5))) .. "&}")
                    ass:draw_start()
                    ass:round_rect_cw(r.x0 + 3, r.y0 + dy + 1, r.x1 - 3, r.y1 + dy - 1,
                        math.max(0, math.min(row_r, (r.y1 - r.y0) / 2 - 1)))
                    ass:draw_stop()
                end
'@
    $oldHNorm = $oldAdvHover.Replace("`r`n", "`n")
    $newHNorm = $newAdvHover.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldHNorm)) {
        $mxNorm = $mxNorm.Replace($oldHNorm, $newHNorm)
    }

    # Make bottom-left Video icon open Stream Quality Switcher on YouTube / web streams
    $oldCyVid = @'
    -- video tracks button
    ne = new_element('cy_video', 'button')
    ne.enabled = (#tracks_osc.video > 0)
    ne.off = (get_track('video') == 0)
    ne.visible = (osc_param.playresx >= 550 - outeroffset)
    ne.content = icons.video
    ne.tooltip_style = osc_styles.tooltip
    ne.flagF = function()
        return mp.get_property("current-tracks/video/lang")
    end
    ne.tooltipF = function()
        local track_id = get_track("video")
        if track_id ~= 0 then
            local total = #tracks_osc.video
            local message = string.format("%s (%d ∕ %d):", texts.video, track_id, total)
            local prop_lang = mp.get_property("current-tracks/video/lang")
            local prop_title = mp.get_property("current-tracks/video/title")
            return tooltip_parts(message, prop_lang, prop_title)
        end
        return (not ne.enabled) and texts.novideo or texts.off, ""
    end
    ne.nothingavailable = texts.novideo
    ne.eventresponder['mbtn_left_up'] =
        function()
            toggle_track_menu('video')
        end
    ne.eventresponder['enter'] =
        function()
            toggle_track_menu('video')
        end
'@
    $newCyVid = @'
    -- video tracks button (opens Stream Quality Switcher on YouTube / web streams)
    ne = new_element('cy_video', 'button')
    local is_web_stream = ((mp.get_property("path") or ""):match("^https?://") ~= nil)
    ne.enabled = is_web_stream or (#tracks_osc.video > 0)
    ne.off = (not is_web_stream) and (get_track('video') == 0)
    ne.visible = (osc_param.playresx >= 550 - outeroffset)
    ne.content = icons.video
    ne.tooltip_style = osc_styles.tooltip
    ne.flagF = function()
        if (mp.get_property("path") or ""):match("^https?://") then return nil end
        return mp.get_property("current-tracks/video/lang")
    end
    ne.tooltipF = function()
        if (mp.get_property("path") or ""):match("^https?://") then
            local h = mp.get_property_number("video-params/h", 0)
            local q = h > 0 and (tostring(h) .. "p") or "Audio Only"
            return "Stream Quality (" .. q .. ") — Click to switch", ""
        end
        local track_id = get_track("video")
        if track_id ~= 0 then
            local total = #tracks_osc.video
            local message = string.format("%s (%d ∕ %d):", texts.video, track_id, total)
            local prop_lang = mp.get_property("current-tracks/video/lang")
            local prop_title = mp.get_property("current-tracks/video/title")
            return tooltip_parts(message, prop_lang, prop_title)
        end
        return (not ne.enabled) and texts.novideo or texts.off, ""
    end
    ne.nothingavailable = texts.novideo
    ne.eventresponder['mbtn_left_up'] =
        function()
            if (mp.get_property("path") or ""):match("^https?://") then
                close_track_menu()
                close_adv_menu()
                mp.commandv("script-binding", "qol/stream-quality")
            else
                toggle_track_menu('video')
            end
        end
    ne.eventresponder['enter'] =
        function()
            if (mp.get_property("path") or ""):match("^https?://") then
                close_track_menu()
                close_adv_menu()
                mp.commandv("script-binding", "qol/stream-quality")
            else
                toggle_track_menu('video')
            end
        end
'@
    $oldVNorm = $oldCyVid.Replace("`r`n", "`n")
    $newVNorm = $newCyVid.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldVNorm)) {
        $mxNorm = $mxNorm.Replace($oldVNorm, $newVNorm)
    }
    $oldOverrides = @'
function adv_menu_overrides()
    -- menupath -> { key, cmd }: applied over the parsed row (same shape),
    -- so the menu always mirrors the effective binds. Presentation-only:
    -- input.conf (and the native menu) is left untouched.
    return {
        -- stale key hints (key rebound elsewhere, row still runs on click)
        ["Navigate > Jump 5 min forward"]  = { key = "_", cmd = "seek 300 exact" },
        ["Navigate > Jump 5 min backward"] = { key = "_", cmd = "seek -300 exact" },
        -- managed mislabel (Up/Down do -/+85 and now volume): keep the row
        -- clickable with the honest command instead of deleting it
        ["Navigate > Jump 30 sec forward"]  = { key = "_", cmd = "seek 30 exact" },
        ["Navigate > Jump 30 sec backward"] = { key = "_", cmd = "seek -30 exact" },
        ["Video > Toggle Deinterlace"]     = { key = "_", cmd = "cycle deinterlace" },
        ["Exit"]                           = { key = "_", cmd = "quit" },
        ["View > Show Audio Tracks"]      = { key = "_", cmd = "script-message-to mpvnet show-audio-tracks" },
        -- click == keybind (row ran the unmanaged variant, key runs the Desuka one)
        ["Subtitle > Cycle/Next"]        = { key = "j", cmd = "script-message-to modernx cycle-sub" },
        ["Audio > Cycle/Next"]           = { key = "a", cmd = "cycle audio" },
        -- stale commands (rebind replaced the action)
        ["Play/Pause"] = { key = "Space", cmd = "cycle pause" },
        ["Toggle Fullscreen"] = { key = "f", cmd = "cycle fullscreen" },
        ["AnimeJaNai > Toggle AnimeJaNai Stats"] = { key = "Ctrl+j", cmd = "script-binding animejanaistats/show_animejanai_stats" },
    }
end
'@
    $newOverrides = @'
function adv_menu_overrides()
    -- Optional presentation overrides: menupath -> { key, cmd }.
    -- Kept empty for native mpv-notty input.conf menus.
    return {}
end
'@
    $oldOvNorm = $oldOverrides.Replace("`r`n", "`n")
    $newOvNorm = $newOverrides.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldOvNorm)) {
        $mxNorm = $mxNorm.Replace($oldOvNorm, $newOvNorm)
    }

    $oldAdvLevel = @'
function adv_menu_level(node, parent_name, header)
    local raw = {}
    if parent_name then raw[#raw + 1] = { back = true, label = "‹ " .. parent_name } end
    for _, e in ipairs(node.order) do
        if e.kind == "sep" then
            raw[#raw + 1] = { sep = true }
        elseif e.kind == "leaf" then
            raw[#raw + 1] = { label = e.label, cmd = e.cmd }
        else
            raw[#raw + 1] = { group = e.node, label = e.node.name .. "  ›" }
        end
    end
    -- collapse separator runs, trim leading/trailing (never the back row)
    local items = {}
    for _, it in ipairs(raw) do
        if it.sep then
            if #items > 0 and not items[#items].sep and not items[#items].back then
                items[#items + 1] = it
            end
        else
            items[#items + 1] = it
        end
    end
    while #items > 0 and items[#items].sep do items[#items] = nil end
    local fontsize = user_opts.track_menu_font_size or 18
    local width = text_width(header or texts.menu or "Menu", fontsize)
    for _, item in ipairs(items) do
        if not item.sep then
            width = math.max(width, text_width(item.label, fontsize))
        end
    end
    return items, width
end
'@
    $newAdvLevel = @'
function adv_menu_item_state(cmd)
    if not cmd or cmd == "" then return nil end
    local c = cmd:gsub("^%s+", ""):gsub("%s+$", "")

    -- QoL persistent & live toggles
    if c == "script-binding qol/toggle-auto-sub" then
        local on = mp.get_property_bool("user-data/qol/auto-find-subs", false)
        return { kind = "toggle", on = on, text = on and "ON" or "OFF" }
    elseif c == "script-binding qol/toggle-auto-skip-oped" then
        local on = mp.get_property_bool("user-data/qol/auto-skip-oped", false)
        return { kind = "toggle", on = on, text = on and "ON" or "OFF" }
    elseif c == "script-binding qol/toggle-auto-pause" then
        local on = mp.get_property_bool("user-data/qol/auto-pause-minimize", false)
        return { kind = "toggle", on = on, text = on and "ON" or "OFF" }
    elseif c == "script-binding qol/toggle-sponsorblock" then
        local on = mp.get_property_bool("user-data/qol/sponsorblock", false)
        return { kind = "toggle", on = on, text = on and "ON" or "OFF" }
    elseif c == "script-binding qol/toggle-discord-rpc" then
        local on = mp.get_property_bool("user-data/qol/discord-rpc", false)
        return { kind = "toggle", on = on, text = on and "ON" or "OFF" }

    -- Native mpv toggles
    elseif c == "cycle sub-visibility" or c == "osd-msg cycle sub-visibility" then
        local on = mp.get_property_bool("sub-visibility", true)
        return { kind = "toggle", on = on, text = on and "ON" or "OFF" }
    elseif c == "osd-msg cycle mute" or c == "cycle mute" then
        local on = mp.get_property_bool("mute", false)
        return { kind = "toggle", on = on, text = on and "ON" or "OFF" }
    elseif c == "script-binding qol/deband" or c == "cycle deband" or c == "osd-msg cycle deband" then
        local on = mp.get_property_bool("deband", false)
        return { kind = "toggle", on = on, text = on and "ON" or "OFF" }
    elseif c == "cycle fullscreen" or c == "osd-msg cycle fullscreen" then
        local on = mp.get_property_bool("fullscreen", false)
        return { kind = "toggle", on = on, text = on and "ON" or "OFF" }
    elseif c == "osd-msg cycle ontop" or c == "cycle ontop" then
        local on = mp.get_property_bool("ontop", false)
        return { kind = "toggle", on = on, text = on and "ON" or "OFF" }
    elseif c:find("loop%-file", 1) then
        local lf = tostring(mp.get_property("loop-file", "no") or "no")
        local on = (lf ~= "no" and lf ~= "0" and lf ~= "" and lf ~= "false")
        return { kind = "toggle", on = on, text = on and "ON" or "OFF" }
    elseif c == "ab-loop" then
        local a = mp.get_property_number("ab-loop-a")
        local b = mp.get_property_number("ab-loop-b")
        if a and b then
            return { kind = "toggle", on = true, text = "ON" }
        elseif a then
            return { kind = "toggle", on = true, warn = true, text = "A SET" }
        end
        return { kind = "toggle", on = false, text = "OFF" }

    -- Live value badges for reset/info rows
    elseif c == "script-binding qol/sub-delay-reset" then
        local d = mp.get_property_number("sub-delay", 0) or 0
        if math.abs(d) >= 0.01 then
            return { kind = "value", accent = true, text = string.format("%+.1fs", d) }
        end
        return { kind = "value", accent = false, text = "0.0s" }
    elseif c == "script-binding qol/pic-reset" then
        local mod = math.abs(mp.get_property_number("brightness", 0) or 0) > 0.01
            or math.abs(mp.get_property_number("contrast", 0) or 0) > 0.01
            or math.abs(mp.get_property_number("saturation", 0) or 0) > 0.01
            or math.abs(mp.get_property_number("gamma", 0) or 0) > 0.01
        return { kind = "value", accent = mod, text = mod and "Modified" or "Default" }

    -- Radio choices: Audio Presets, Anime4K Modes, Playback Speed
    elseif c == "script-binding qol/audio-default"
        or c == "script-binding qol/audio-night"
        or c == "script-binding qol/audio-voice"
        or c == "script-binding qol/audio-bass" then
        local preset = mp.get_property("user-data/qol/audio-preset", "default")
        local target = c:match("qol/audio%-(%w+)$")
        return { kind = "radio", active = (preset == target) }
    elseif c == "script-binding qol/shader-off"
        or c == "script-binding qol/shader-crisp"
        or c == "script-binding qol/shader-soft" then
        local mode = mp.get_property("user-data/qol/shader-mode", "off")
        local target = c:match("qol/shader%-(%w+)$")
        return { kind = "radio", active = (mode == target) }
    else
        local spd = c:match("set%s+speed%s+([%d%.]+)$")
        if spd then
            local target = tonumber(spd)
            local cur = mp.get_property_number("speed", 1.0)
            if target and cur then
                return { kind = "radio", active = (math.abs(cur - target) < 0.01) }
            end
        end
    end
    return nil
end

function adv_menu_group_state(name)
    if not name or name == "" then return nil end
    if name == "Anime4K" then
        local mode = mp.get_property("user-data/qol/shader-mode", "off")
        if mode == "crisp" then return { kind = "group_val", accent = true, text = "Crisp" }
        elseif mode == "soft" then return { kind = "group_val", accent = true, text = "Soft" }
        else return { kind = "group_val", accent = false, text = "Off" } end
    elseif name == "Preset" then
        local p = mp.get_property("user-data/qol/audio-preset", "default")
        local map = { default = "Flat", night = "Night", voice = "Voice", bass = "Bass" }
        return { kind = "group_val", accent = (p ~= "default"), text = map[p] or p }
    elseif name == "Speed" then
        local spd = mp.get_property_number("speed", 1.0) or 1.0
        local txt = string.format("%.2gx", spd)
        return { kind = "group_val", accent = (math.abs(spd - 1.0) >= 0.01), text = txt }
    elseif name == "Picture" then
        local mod = math.abs(mp.get_property_number("brightness", 0) or 0) > 0.01
            or math.abs(mp.get_property_number("contrast", 0) or 0) > 0.01
            or math.abs(mp.get_property_number("saturation", 0) or 0) > 0.01
            or math.abs(mp.get_property_number("gamma", 0) or 0) > 0.01
        if mod then return { kind = "group_val", accent = true, text = "Modified" } end
        return nil
    elseif name == "Subtitles" then
        if mp.get_property_bool("idle-active", true) then return nil end
        local sid = mp.get_property("sid", "no")
        local has_sel = (sid ~= nil and sid ~= "no" and sid ~= "false" and sid ~= "")
        local vis = mp.get_property_bool("sub-visibility", true)
        if has_sel and vis then
            return { kind = "group_val", ok = true, text = "ON" }
        elseif has_sel and not vis then
            return { kind = "group_val", warn = true, text = "Hidden" }
        end
        return { kind = "group_val", accent = false, text = "None" }
    end
    return nil
end

function adv_menu_level(node, parent_name, header)
    local raw = {}
    if parent_name then raw[#raw + 1] = { back = true, label = "‹ " .. parent_name } end
    for _, e in ipairs(node.order) do
        if e.kind == "sep" then
            raw[#raw + 1] = { sep = true }
        elseif e.kind == "leaf" then
            raw[#raw + 1] = { label = e.label, cmd = e.cmd, state = adv_menu_item_state(e.cmd) }
        else
            local gst = adv_menu_group_state(e.node.name)
            raw[#raw + 1] = {
                group = e.node,
                label = gst and e.node.name or (e.node.name .. "  ›"),
                state = gst,
            }
        end
    end
    -- collapse separator runs, trim leading/trailing (never the back row)
    local items = {}
    for _, it in ipairs(raw) do
        if it.sep then
            if #items > 0 and not items[#items].sep and not items[#items].back then
                items[#items + 1] = it
            end
        else
            items[#items + 1] = it
        end
    end
    while #items > 0 and items[#items].sep do items[#items] = nil end
    local fontsize = user_opts.track_menu_font_size or 18
    local badge_fs = math.max(11, math.floor(fontsize * 0.78 + 0.5))
    local radio_prefix_w = text_width("●  ", fontsize)
    local width = text_width(header or texts.menu or "Menu", fontsize)
    for _, item in ipairs(items) do
        if not item.sep then
            local w = text_width(item.label, fontsize)
            local st = item.state
            if st and st.kind == "toggle" then
                local btxt = (st.on and "● " or "○ ") .. st.text
                w = w + 18 + text_width(btxt, badge_fs) + 14
            elseif st and st.kind == "value" then
                w = w + 18 + text_width(st.text, badge_fs) + 12
            elseif st and st.kind == "group_val" then
                w = w + 18 + text_width(st.text, badge_fs) + 12 + text_width("  ›", fontsize)
            elseif st and st.kind == "radio" then
                w = w + radio_prefix_w
            end
            width = math.max(width, w)
        end
    end
    return items, width
end
'@
    $oldALNorm = $oldAdvLevel.Replace("`r`n", "`n")
    $newALNorm = $newAdvLevel.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldALNorm)) {
        $mxNorm = $mxNorm.Replace($oldALNorm, $newALNorm)
    }

    $oldAdvRow = @'
                local style = "{\\blur0\\bord0\\1c&HFFFFFF&\\fs" .. g.fontsize .. "\\fn" .. user_opts.font .. "\\alpha&H" .. fa .. "&}"
                local tx = g.x0 + g.pad_x
                local ty = (r.y0 + r.y1) / 2 + dy
                local avail = r.x1 - tx - 4
                ass:new_event()
                ass:pos(tx, ty)
                ass:an(4)
                ass:append(style)
                ass:append(track_menu_fit(item.label, avail, g.fontsize))
'@
    $newAdvRow = @'
                local tx = g.x0 + g.pad_x
                local ty = (r.y0 + r.y1) / 2 + dy
                local avail = r.x1 - tx - 4
                local st = item.state
                if st and st.kind == "toggle" then
                    local badge_fs = math.max(11, math.floor(g.fontsize * 0.78 + 0.5))
                    local btxt = (st.on and "● " or "○ ") .. st.text
                    local bw = text_width(btxt, badge_fs) + 14
                    local bh = math.max(14, math.floor(g.row_h * 0.66))
                    local bx1 = r.x1 - g.pad_x + 4
                    local bx0 = bx1 - bw
                    local on_col = st.warn
                        and osc_color_convert(sanitize_hex_color(user_opts.toast_warn_color, "#FBBF24"))
                        or osc_color_convert(sanitize_hex_color(user_opts.toast_success_color, "#34D399"))
                    local off_col = "78868A"
                    local pill_col = st.on and on_col or "FFFFFF"
                    local pill_op = st.on and 0.18 or 0.07
                    local pill_aa = string.format("%02X", math.floor((1 - pill_op * fade) * 255 + 0.5))

                    ass:new_event()
                    ass:pos(0, 0)
                    ass:an(7)
                    ass:append("{\\blur0\\bord0\\1c&H" .. pill_col .. "&\\alpha&H" .. pill_aa .. "&}")
                    ass:draw_start()
                    ass:round_rect_cw(bx0, ty - bh / 2, bx1, ty + bh / 2, bh / 2)
                    ass:draw_stop()

                    ass:new_event()
                    ass:pos((bx0 + bx1) / 2, ty)
                    ass:an(5)
                    ass:append("{\\blur0\\bord0\\1c&H" .. (st.on and on_col or off_col) .. "&\\fs" .. badge_fs
                        .. "\\fn" .. user_opts.font .. (st.on and "\\b1" or "\\b0") .. "\\alpha&H" .. fa .. "&}")
                    ass:append(btxt)

                    avail = math.max(20, (bx0 - 10) - tx)
                    local style = "{\\blur0\\bord0\\1c&HFFFFFF&\\fs" .. g.fontsize .. "\\fn" .. user_opts.font .. "\\alpha&H" .. fa .. "&}"
                    ass:new_event()
                    ass:pos(tx, ty)
                    ass:an(4)
                    ass:append(style)
                    ass:append(track_menu_fit(item.label, avail, g.fontsize))
                elseif st and (st.kind == "value" or st.kind == "group_val") then
                    local badge_fs = math.max(11, math.floor(g.fontsize * 0.78 + 0.5))
                    local chev_w = (st.kind == "group_val") and text_width("  ›", g.fontsize) or 0
                    local bw = text_width(st.text, badge_fs) + 12
                    local bh = math.max(14, math.floor(g.row_h * 0.64))
                    local right_edge = r.x1 - g.pad_x + 4
                    local bx1 = right_edge - chev_w
                    local bx0 = bx1 - bw
                    local vcol = "78868A"
                    local active_v = false
                    if st.ok then
                        vcol = osc_color_convert(sanitize_hex_color(user_opts.toast_success_color, "#34D399"))
                        active_v = true
                    elseif st.warn then
                        vcol = osc_color_convert(sanitize_hex_color(user_opts.toast_warn_color, "#FBBF24"))
                        active_v = true
                    elseif st.accent then
                        vcol = osc_color_convert(sanitize_hex_color(user_opts.seekbarfg_color, "#E85D4A"))
                        active_v = true
                    end
                    local pill_col = active_v and vcol or "FFFFFF"
                    local pill_op = active_v and 0.16 or 0.06
                    local pill_aa = string.format("%02X", math.floor((1 - pill_op * fade) * 255 + 0.5))

                    ass:new_event()
                    ass:pos(0, 0)
                    ass:an(7)
                    ass:append("{\\blur0\\bord0\\1c&H" .. pill_col .. "&\\alpha&H" .. pill_aa .. "&}")
                    ass:draw_start()
                    ass:round_rect_cw(bx0, ty - bh / 2, bx1, ty + bh / 2, bh / 2)
                    ass:draw_stop()

                    ass:new_event()
                    ass:pos((bx0 + bx1) / 2, ty)
                    ass:an(5)
                    ass:append("{\\blur0\\bord0\\1c&H" .. vcol .. "&\\fs" .. badge_fs
                        .. "\\fn" .. user_opts.font .. (active_v and "\\b1" or "\\b0") .. "\\alpha&H" .. fa .. "&}")
                    ass:append(st.text)

                    if st.kind == "group_val" then
                        ass:new_event()
                        ass:pos(right_edge, ty)
                        ass:an(6)
                        ass:append("{\\blur0\\bord0\\1c&H999999&\\fs" .. g.fontsize .. "\\fn" .. user_opts.font .. "\\alpha&H" .. fa .. "&}")
                        ass:append("›")
                    end

                    avail = math.max(20, (bx0 - 10) - tx)
                    local style = "{\\blur0\\bord0\\1c&HFFFFFF&\\fs" .. g.fontsize .. "\\fn" .. user_opts.font .. "\\alpha&H" .. fa .. "&}"
                    ass:new_event()
                    ass:pos(tx, ty)
                    ass:an(4)
                    ass:append(style)
                    ass:append(track_menu_fit(item.label, avail, g.fontsize))
                elseif st and st.kind == "radio" then
                    local dot_w = text_width("●  ", g.fontsize)
                    local accent_col = osc_color_convert(sanitize_hex_color(user_opts.seekbarfg_color, "#E85D4A"))
                    local off_col = "78868A"
                    ass:new_event()
                    ass:pos(tx, ty)
                    ass:an(4)
                    ass:append("{\\blur0\\bord0\\1c&H" .. (st.active and accent_col or off_col) .. "&\\fs" .. g.fontsize
                        .. "\\fn" .. user_opts.font .. "\\alpha&H" .. fa .. "&}")
                    ass:append(st.active and "●" or "○")

                    local lcol = st.active and "FFFFFF" or "C5C2B6"
                    local lbold = st.active and "\\b1" or "\\b0"
                    ass:new_event()
                    ass:pos(tx + dot_w, ty)
                    ass:an(4)
                    ass:append("{\\blur0\\bord0\\1c&H" .. lcol .. "&\\fs" .. g.fontsize
                        .. "\\fn" .. user_opts.font .. lbold .. "\\alpha&H" .. fa .. "&}")
                    ass:append(track_menu_fit(item.label, math.max(20, avail - dot_w), g.fontsize))
                else
                    local style = "{\\blur0\\bord0\\1c&HFFFFFF&\\fs" .. g.fontsize .. "\\fn" .. user_opts.font .. "\\alpha&H" .. fa .. "&}"
                    ass:new_event()
                    ass:pos(tx, ty)
                    ass:an(4)
                    ass:append(style)
                    ass:append(track_menu_fit(item.label, avail, g.fontsize))
                end
'@
    $oldARNorm = $oldAdvRow.Replace("`r`n", "`n")
    $newARNorm = $newAdvRow.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldARNorm)) {
        $mxNorm = $mxNorm.Replace($oldARNorm, $newARNorm)
    }

    $oldShaderSt = @'
function shader_state()
    local a4k, ajn = nil, nil
    local raw = mp.get_property_native("glsl-shaders", nil)
    local parts = {}
    if type(raw) == "table" then
        parts = raw
    elseif type(raw) == "string" and raw ~= "" then
        for p in raw:gmatch("([^;,]+)") do parts[#parts + 1] = p end
    end
    local set = {}
    for _, p in ipairs(parts) do
        local base = tostring(p):match("^%s*(.-)%s*$"):match("([^/\\]+)$")
        if base then set[base] = true end
    end
    if set["Anime4K_Upscale_CNN_x2_M.glsl"] then
'@
    $newShaderSt = @'
function shader_state()
    local a4k, ajn = nil, nil
    local qol_mode = mp.get_property("user-data/qol/shader-mode", nil)
    if qol_mode == "crisp" then
        a4k = "Anime4K Mode A (Crisp)"
    elseif qol_mode == "soft" then
        a4k = "Anime4K Mode B (Soft)"
    end
    local raw = mp.get_property_native("glsl-shaders", nil)
    local parts = {}
    if type(raw) == "table" then
        parts = raw
    elseif type(raw) == "string" and raw ~= "" then
        for p in raw:gmatch("([^;,]+)") do parts[#parts + 1] = p end
    end
    local set = {}
    for _, p in ipairs(parts) do
        local base = tostring(p):match("^%s*(.-)%s*$"):match("([^/\\]+)$")
        if base then set[base] = true end
    end
    if not a4k and set["Anime4K_Upscale_CNN_x2_M.glsl"] then
'@
    $oldSSNorm = $oldShaderSt.Replace("`r`n", "`n")
    $newSSNorm = $newShaderSt.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldSSNorm)) {
        $mxNorm = $mxNorm.Replace($oldSSNorm, $newSSNorm)
    }

    $oldShaderFb = @'
    elseif next(set) ~= nil then
        for base in pairs(set) do
            if base:match("^Anime4K_") then
                a4k = "Anime4K custom" -- partial Anime4K chain (other shaders stay unreported)
                break
            end
        end
    end
'@
    $newShaderFb = @'
    elseif not a4k and next(set) ~= nil then
        for base in pairs(set) do
            if base:match("^Anime4K_") then
                a4k = "Anime4K custom" -- partial Anime4K chain (other shaders stay unreported)
                break
            end
        end
    end
'@
    $oldSFNorm = $oldShaderFb.Replace("`r`n", "`n")
    $newSFNorm = $newShaderFb.Replace("`r`n", "`n")
    if ($mxNorm.Contains($oldSFNorm)) {
        $mxNorm = $mxNorm.Replace($oldSFNorm, $newSFNorm)
    }

    [System.IO.File]::WriteAllText($mxPath, $mxNorm, (New-Object System.Text.UTF8Encoding($false)))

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
