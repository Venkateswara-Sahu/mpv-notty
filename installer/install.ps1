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
    $mxText = $mxText.Replace(
        'mp.commandv("script-message-to", "custom_screenshot_folder", "custom_screenshot_folder-shot", user_opts.screenshot_flag) -- >>> EDIT Desuka <<< -- numbered via script, never collides',
        'mp.commandv("script-binding", "qol/screenshot")'
    )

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
