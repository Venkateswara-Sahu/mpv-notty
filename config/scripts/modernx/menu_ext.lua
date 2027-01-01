-- =============================================================================
-- menu_ext.lua — Studio Obsidian & Platinum Design System & Menu Extensions
--   • Shared frosted obsidian glass primitives (ambient drop shadow, hairline
--     border, specular top rim, left-edge accent bar, keycaps, capsule switches)
--   • Stay-open toggles, radio options, and inline [-] value [+] steppers
--   • Right-aligned keycaps & chevrons, refined breadcrumb headers
--   • Smart anchored CC track popover (Online Search + Auto-Find + Load File)
-- =============================================================================

local mp = require("mp")
local utils = require("mp.utils")
local M = {}

local host = nil

function M.init(ctx)
    host = ctx
end

-- =============================================================================
-- Color & Glass Primitives (shared by main.lua, menu_ext.lua & picker.lua)
-- =============================================================================
function M.hex_to_rgb(hex)
    local h = tostring(hex or ""):gsub("^#", "")
    if #h ~= 6 then return 16, 16, 20 end
    return tonumber(h:sub(1, 2), 16) or 16,
           tonumber(h:sub(3, 4), 16) or 16,
           tonumber(h:sub(5, 6), 16) or 20
end

function M.rgb_to_hex(r, g, b)
    local function cl(v) return math.max(0, math.min(255, math.floor(v + 0.5))) end
    return string.format("#%02X%02X%02X", cl(r), cl(g), cl(b))
end

function M.blend_hex(c1, c2, t)
    local r1, g1, b1 = M.hex_to_rgb(c1)
    local r2, g2, b2 = M.hex_to_rgb(c2)
    return M.rgb_to_hex(r1 + (r2 - r1) * t, g1 + (g2 - g1) * t, b1 + (b2 - b1) * t)
end

function M.luminance(hex)
    local r, g, b = M.hex_to_rgb(hex)
    return 0.299 * r + 0.587 * g + 0.114 * b
end

function M.contrast_bgr(hex)
    -- Return ASS BGR for crisp dark obsidian (#101014 -> 141010) on light/platinum accents,
    -- or pure white (FFFFFF) on darker user-customized accents.
    return M.luminance(hex) > 150 and "141010" or "FFFFFF"
end

function M.alpha_hex(op)
    local a = math.max(0, math.min(255, math.floor((1 - math.max(0, math.min(1, op))) * 255 + 0.5)))
    return string.format("%02X", a)
end

local _pal_cache = nil
local _pal_bg, _pal_bd, _pal_fg, _pal_acc, _pal_ok, _pal_warn, _pal_err, _pal_op

function M.palette()
    local uo = host.user_opts
    if _pal_cache
        and _pal_bg == uo.track_menu_bg_color
        and _pal_bd == uo.track_menu_border_color
        and _pal_fg == uo.title_color
        and _pal_acc == uo.seekbarfg_color
        and _pal_ok == uo.toast_success_color
        and _pal_warn == uo.toast_warn_color
        and _pal_err == uo.toast_error_color
        and _pal_op == uo.track_menu_bg_opacity then
        return _pal_cache
    end
    _pal_bg = uo.track_menu_bg_color
    _pal_bd = uo.track_menu_border_color
    _pal_fg = uo.title_color
    _pal_acc = uo.seekbarfg_color
    _pal_ok = uo.toast_success_color
    _pal_warn = uo.toast_warn_color
    _pal_err = uo.toast_error_color
    _pal_op = uo.track_menu_bg_opacity

    local bg_hex = host.sanitize_hex_color(_pal_bg, "#101014")
    local bd_hex = host.sanitize_hex_color(_pal_bd, "#2A2C36")
    local fg_hex = host.sanitize_hex_color(_pal_fg, "#F5F6F8")
    local acc_hex = host.sanitize_hex_color(_pal_acc, "#ECEEF2")
    local ok_hex = host.sanitize_hex_color(_pal_ok, "#34D399")
    local warn_hex = host.sanitize_hex_color(_pal_warn, "#F59E0B")
    local err_hex = host.sanitize_hex_color(_pal_err, "#F87171")
    local bg_op = tonumber(_pal_op)
    if bg_op == nil or bg_op < 0 or bg_op > 1 then bg_op = 0.96 end

    _pal_cache = {
        bg_hex = bg_hex, bg = host.osc_color_convert(bg_hex), bg_op = bg_op,
        bd_hex = bd_hex, bd = host.osc_color_convert(bd_hex),
        surf = host.osc_color_convert(M.blend_hex(bg_hex, fg_hex, 0.055)),
        hov = host.osc_color_convert(M.blend_hex(bg_hex, fg_hex, 0.095)),
        keycap = host.osc_color_convert(M.blend_hex(bg_hex, "#000000", 0.30)),
        fg = host.osc_color_convert(fg_hex),
        fg_dim = host.osc_color_convert(M.blend_hex(bg_hex, fg_hex, 0.62)),
        fg_muted = host.osc_color_convert(M.blend_hex(bg_hex, fg_hex, 0.44)),
        acc_hex = acc_hex, acc = host.osc_color_convert(acc_hex),
        on_acc = M.contrast_bgr(acc_hex),
        ok_hex = ok_hex, ok = host.osc_color_convert(ok_hex),
        on_ok = M.contrast_bgr(ok_hex),
        warn_hex = warn_hex, warn = host.osc_color_convert(warn_hex),
        err = host.osc_color_convert(err_hex),
    }
    return _pal_cache
end

function M.hover_bg_bgr() return M.palette().hov end
function M.surface_bgr() return M.palette().surf end

-- =============================================================================
-- ISO-639-2 (3-letter MKV/OpenSubtitles) -> ISO-639-1 (2-letter flag/name key)
-- =============================================================================
local LANG3_TO_2 = {
    eng = "en", jpn = "ja", spa = "es", spl = "es-419", lat = "es-419",
    fre = "fr", fra = "fr", ger = "de", deu = "de",
    por = "pt", pob = "pt-BR", ita = "it", rus = "ru",
    kor = "ko", chi = "zh", zho = "zh", zht = "zh", cmn = "zh", yue = "zh",
    ara = "ar", hin = "hi", pol = "pl", dut = "nl", nld = "nl",
    swe = "sv", dan = "da", nor = "no", nob = "nb", nno = "no",
    fin = "fi", vie = "vi", tha = "th", ind = "id", tur = "tr",
    cat = "ca", baq = "eu", eus = "eu", glg = "gl",
    cze = "cs", ces = "cs", slo = "sk", slk = "sk",
    hun = "hu", rum = "ro", ron = "ro", bul = "bg", ukr = "uk",
    srp = "sr", hrv = "hr", slv = "sl", mac = "mk", mkd = "mk",
    heb = "he", per = "fa", fas = "fa", may = "ms", msa = "ms",
    tam = "ta", tel = "te", ben = "bn", gre = "el", ell = "el",
    fil = "fil", tgl = "fil",
}

function M.normalize_lang(lang)
    if type(lang) ~= "string" or lang == "" then return lang end
    local s = lang:gsub("^%s+", ""):gsub("%s+$", ""):gsub("_", "-")
    local low = s:lower()
    if LANG3_TO_2[low] then return LANG3_TO_2[low] end
    local base, reg = low:match("^([a-z]+)%-([a-z0-9]+)$")
    if base then
        local b2 = LANG3_TO_2[base] or base
        if #reg == 2 then
            return b2 .. "-" .. reg:upper()
        end
        return b2 .. "-" .. reg
    end
    return low
end

-- Unified 3.5px rounded scrollbar shared across track_menu, adv_menu & picker
function M.draw_scrollbar(ass, right_x, top, bottom, visible, total, offset, fade, p)
    if not total or total <= (visible or 0) or bottom <= top then return end
    p = p or M.palette()
    local sb_w = 3.5
    local x1 = right_x
    local x0 = x1 - sb_w
    local track_h = bottom - top
    local thumb_h = math.max(20, track_h * (visible / total))
    local max_off = math.max(1, total - visible)
    local frac = math.max(0, math.min(1, (offset or 0) / max_off))
    local ty = top + (track_h - thumb_h) * frac

    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.surf .. "&\\alpha&H" .. M.alpha_hex(0.75 * fade) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(x0, top, x1, bottom, sb_w / 2)
    ass:draw_stop()

    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.fg_muted .. "&\\alpha&H" .. M.alpha_hex(0.85 * fade) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(x0, ty, x1, ty + thumb_h, sb_w / 2)
    ass:draw_stop()
end

-- UTF-8 safe byte-budget truncation (never splits a multi-byte codepoint)
function M.utf8_truncate_bytes(s, max_bytes)
    s = tostring(s or "")
    if not max_bytes or max_bytes <= 0 then return "" end
    if #s <= max_bytes then return s end
    local i = max_bytes
    -- Walk back past any UTF-8 continuation bytes (10xxxxxx = 0x80..0xBF)
    while i > 0 do
        local b = s:byte(i)
        if b < 0x80 or b >= 0xC0 then break end
        i = i - 1
    end
    if i <= 0 then return "" end
    local lead = s:byte(i)
    local seq_len = 1
    if lead >= 0xF0 then seq_len = 4
    elseif lead >= 0xE0 then seq_len = 3
    elseif lead >= 0xC0 then seq_len = 2 end
    if i + seq_len - 1 > max_bytes then
        return s:sub(1, i - 1)
    end
    return s:sub(1, i + seq_len - 1)
end

-- Elevated obsidian glass card: soft ambient drop shadow + border + surface + subtle top sheen
function M.draw_glass_card(ass, x0, y0, x1, y1, rad, fade, p)
    p = p or M.palette()
    local r = math.max(6, rad or 10)
    local body_op = math.max(0.95, p.bg_op or 0.96)
    -- Soft ambient drop shadow
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur14\\bord0\\1c&H000000&\\alpha&H" .. M.alpha_hex(0.50 * fade) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(x0 - 2, y0 + 4, x1 + 2, y1 + 8, r + 2)
    ass:draw_stop()

    -- Crisp 1px hairline border
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.bd .. "&\\alpha&H" .. M.alpha_hex(0.90 * fade) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(x0 - 1, y0 - 1, x1 + 1, y1 + 1, r + 1)
    ass:draw_stop()

    -- Obsidian glass body (high-contrast opacity prevents underlying OSC text bleed)
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.bg .. "&\\alpha&H" .. M.alpha_hex(body_op * fade) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(x0, y0, x1, y1, r)
    ass:draw_stop()

    -- Whisper-subtle top specular highlight (gives glass depth)
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&HFFFFFF&\\alpha&H" .. M.alpha_hex(0.08 * fade) .. "&}")
    ass:draw_start()
    ass:rect_cw(x0 + r, y0 + 0.5, x1 - r, y0 + 1.5)
    ass:draw_stop()
end

-- Signature mpv-notty row selection highlight (echoes ModernX left-bar toast language)
function M.draw_row_highlight(ass, x0, y0, x1, y1, row_r, active_accent, fade, p)
    p = p or M.palette()
    local rx0, ry0, rx1, ry1 = x0 + 3, y0 + 1, x1 - 3, y1 - 1
    local rr = math.max(0, math.min(row_r or 6, (ry1 - ry0) / 2 - 1))
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    if active_accent then
        ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&\\alpha&H" .. M.alpha_hex(0.13 * fade) .. "&}")
    else
        ass:append("{\\blur0\\bord0\\1c&H" .. p.hov .. "&\\alpha&H" .. M.alpha_hex(0.92 * fade) .. "&}")
    end
    ass:draw_start()
    ass:round_rect_cw(rx0, ry0, rx1, ry1, rr)
    ass:draw_stop()

    -- Left vertical accent bar on active/hovered selection
    local bar_h = math.max(10, (ry1 - ry0) * 0.56)
    local by0 = (ry0 + ry1) / 2 - bar_h / 2
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&\\alpha&H" .. M.alpha_hex((active_accent and 0.96 or 0.72) * fade) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(rx0 + 2, by0, rx0 + 4.8, by0 + bar_h, 1.4)
    ass:draw_stop()
end

-- Sleek tactile mini capsule toggle switch (32x17px)
function M.draw_switch(ass, right_x, cy, on, fade, warn, p)
    p = p or M.palette()
    local sw, sh = 32, 17
    local x1 = right_x
    local x0 = x1 - sw
    local y0, y1 = cy - sh / 2, cy + sh / 2

    local track_col = on and (warn and p.warn or p.ok) or p.surf
    local track_op = (on and 0.92 or 0.95) * fade
    local bd_col = on and track_col or p.bd

    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. bd_col .. "&\\alpha&H" .. M.alpha_hex(0.75 * fade) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(x0 - 0.8, y0 - 0.8, x1 + 0.8, y1 + 0.8, (sh + 1.6) / 2)
    ass:draw_stop()

    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. track_col .. "&\\alpha&H" .. M.alpha_hex(track_op) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(x0, y0, x1, y1, sh / 2)
    ass:draw_stop()

    local kr = 5.8
    local kx = on and (x1 - sh / 2) or (x0 + sh / 2)
    local kcol = on and (warn and M.contrast_bgr(p.warn_hex) or p.on_ok) or p.fg_muted
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. kcol .. "&\\alpha&H" .. M.alpha_hex(0.98 * fade) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(kx - kr, cy - kr, kx + kr, cy + kr, kr)
    ass:draw_stop()
    return sw
end

-- Human-friendly shortcut formatting ("SPACE" -> "Space", "Ctrl+Shift+s" -> "Ctrl+Shift+S")
function M.format_key_label(k)
    if not k or k == "" or k == "_" then return nil end
    local s = tostring(k)
    if s == "SPACE" then return "Space"
    elseif s == "BS" then return "Backspace"
    elseif s == "ESC" then return "Esc"
    elseif s == "PGUP" then return "PgUp"
    elseif s == "PGDWN" then return "PgDn"
    elseif s == "TAB" then return "Tab" end
    -- Capitalize trailing single key after '+' (e.g. Ctrl+Shift+s -> Ctrl+Shift+S)
    s = s:gsub("%+(%a)$", function(c) return "+" .. c:upper() end)
    return s
end

-- Recessed keycap pill (clearly distinguishes shortcuts from live status badges)
function M.draw_keycap(ass, right_x, cy, key_txt, fade, p)
    p = p or M.palette()
    local fs = 11
    local kw = math.max(22, math.floor(host.text_width(key_txt, fs) + 12))
    local kh = 18
    local x1 = right_x
    local x0 = x1 - kw
    local y0, y1 = cy - kh / 2, cy + kh / 2

    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.bd .. "&\\alpha&H" .. M.alpha_hex(0.68 * fade) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(x0 - 0.8, y0 - 0.8, x1 + 0.8, y1 + 0.8, 5)
    ass:draw_stop()

    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.keycap .. "&\\alpha&H" .. M.alpha_hex(0.90 * fade) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(x0, y0, x1, y1, 4.5)
    ass:draw_stop()

    ass:new_event(); ass:pos((x0 + x1) / 2, cy); ass:an(5)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.fg_dim .. "&\\fs" .. fs .. "\\fn" .. host.user_opts.font
        .. "\\alpha&H" .. M.alpha_hex(0.92 * fade) .. "&}")
    ass:append(key_txt)
    return kw
end

-- =============================================================================
-- Silent In-Menu Action Runner (suppresses noisy duplicate echo toasts)
-- =============================================================================
local silent_timer = nil

function M.run_silent_cmd(cmd)
    if not cmd or cmd == "" then return end
    mp.set_property_bool("user-data/modernx/silent-menu-click", true)
    if silent_timer then silent_timer:kill() end
    silent_timer = mp.add_timeout(0.18, function()
        silent_timer = nil
        mp.set_property_bool("user-data/modernx/silent-menu-click", false)
    end)
    local ok, err = pcall(mp.command, cmd)
    if not ok then
        host.show_toast(tostring(err or "failed"), "warn", "modernx-menu")
    end
end

-- =============================================================================
-- Inline Stepper Definitions (auto-collapses noisy +/- pairs in adv_menu)
-- =============================================================================
local STEPPER_DEFS = {
    sub_scale = {
        label = "Subtitle Size",
        read = function()
            local v = mp.get_property_number("sub-scale", 1.0) or 1.0
            return string.format("%.1fx", v), math.abs(v - 1.0) >= 0.02
        end,
        step = function(dir, big)
            mp.commandv("no-osd", "add", "sub-scale", tostring(dir * (big and 0.2 or 0.1)))
        end,
        reset = function() mp.set_property_number("sub-scale", 1.0) end,
    },
    sub_delay = {
        label = "Subtitle Sync",
        read = function()
            local v = mp.get_property_number("sub-delay", 0) or 0
            if math.abs(v) < 0.01 then return "0.0s", false end
            return string.format("%+.1fs", v), true
        end,
        step = function(dir, big)
            mp.commandv("no-osd", "add", "sub-delay", tostring(dir * (big and 1.0 or 0.1)))
        end,
        reset = function() M.run_silent_cmd("script-binding qol/sub-delay-reset") end,
    },
    brightness = {
        label = "Brightness",
        read = function()
            local v = math.floor((mp.get_property_number("brightness", 0) or 0) + 0.5)
            return v == 0 and "0" or string.format("%+d", v), v ~= 0
        end,
        step = function(dir, big)
            local cur = mp.get_property_number("brightness", 0) or 0
            mp.set_property_number("brightness", math.max(-100, math.min(100, cur + dir * (big and 10 or 5))))
        end,
        reset = function() mp.set_property_number("brightness", 0) end,
    },
    contrast = {
        label = "Contrast",
        read = function()
            local v = math.floor((mp.get_property_number("contrast", 0) or 0) + 0.5)
            return v == 0 and "0" or string.format("%+d", v), v ~= 0
        end,
        step = function(dir, big)
            local cur = mp.get_property_number("contrast", 0) or 0
            mp.set_property_number("contrast", math.max(-100, math.min(100, cur + dir * (big and 10 or 5))))
        end,
        reset = function() mp.set_property_number("contrast", 0) end,
    },
    saturation = {
        label = "Saturation",
        read = function()
            local v = math.floor((mp.get_property_number("saturation", 0) or 0) + 0.5)
            return v == 0 and "0" or string.format("%+d", v), v ~= 0
        end,
        step = function(dir, big)
            local cur = mp.get_property_number("saturation", 0) or 0
            mp.set_property_number("saturation", math.max(-100, math.min(100, cur + dir * (big and 10 or 5))))
        end,
        reset = function() mp.set_property_number("saturation", 0) end,
    },
    gamma = {
        label = "Gamma",
        read = function()
            local v = math.floor((mp.get_property_number("gamma", 0) or 0) + 0.5)
            return v == 0 and "0" or string.format("%+d", v), v ~= 0
        end,
        step = function(dir, big)
            local cur = mp.get_property_number("gamma", 0) or 0
            mp.set_property_number("gamma", math.max(-100, math.min(100, cur + dir * (big and 10 or 5))))
        end,
        reset = function() mp.set_property_number("gamma", 0) end,
    },
}

local CMD_TO_STEPPER = {
    ["add sub-scale 0.1"]                  = "sub_scale",
    ["add sub-scale -0.1"]                 = "sub_scale",
    ["add sub-delay -0.1"]                 = "sub_delay",
    ["add sub-delay 0.1"]                  = "sub_delay",
    ["add sub-delay -1.0"]                 = "sub_delay",
    ["add sub-delay 1.0"]                  = "sub_delay",
    ["script-binding qol/sub-delay-reset"] = "sub_delay",
    ["script-binding qol/bright-up"]       = "brightness",
    ["script-binding qol/bright-down"]     = "brightness",
    ["script-binding qol/contrast-up"]     = "contrast",
    ["script-binding qol/contrast-down"]   = "contrast",
    ["script-binding qol/sat-up"]          = "saturation",
    ["script-binding qol/sat-down"]        = "saturation",
    ["script-binding qol/gamma-up"]        = "gamma",
    ["script-binding qol/gamma-down"]      = "gamma",
}

local function norm_cmd(cmd)
    return tostring(cmd or ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
end

function M.stepper_state(stepper_id)
    local def = STEPPER_DEFS[stepper_id]
    if not def then return nil end
    local txt, mod = def.read()
    return { kind = "stepper", id = stepper_id, text = txt, accent = mod }
end

function M.transform_adv_raw(raw)
    local out = {}
    local seen_steppers = {}
    for _, it in ipairs(raw) do
        if it.cmd then
            local sid = CMD_TO_STEPPER[norm_cmd(it.cmd)]
            if sid and STEPPER_DEFS[sid] then
                if not seen_steppers[sid] then
                    seen_steppers[sid] = true
                    out[#out + 1] = {
                        label = STEPPER_DEFS[sid].label,
                        stepper_id = sid,
                        state = M.stepper_state(sid),
                    }
                end
            else
                out[#out + 1] = it
            end
        else
            out[#out + 1] = it
        end
    end
    return out
end

function M.stepper_width(fontsize)
    local badge_fs = math.max(11, math.floor(fontsize * 0.78 + 0.5))
    return 24 + 54 + 24 + 14 + math.max(0, host.text_width("+10.0s", badge_fs) - 46)
end

function M.stepper_zones(r, pad_x, row_h, fontsize)
    local bh = math.max(18, math.floor(row_h * 0.72))
    local bw = math.max(22, bh + 2)
    local vw = math.max(50, math.floor(host.text_width("+10.0s", math.max(11, math.floor(fontsize * 0.78 + 0.5))) + 12))
    local gap = 4
    local right_edge = r.x1 - pad_x + 4
    local px1 = right_edge
    local px0 = px1 - bw
    local vx1 = px0 - gap
    local vx0 = vx1 - vw
    local mx1 = vx0 - gap
    local mx0 = mx1 - bw
    return {
        minus = { x0 = mx0, x1 = mx1 },
        val   = { x0 = vx0, x1 = vx1 },
        plus  = { x0 = px0, x1 = px1 },
        bh = bh,
        left_edge = mx0,
    }
end

function M.render_stepper_row(ass, item, r, g, dy, fade, mx, my, fa)
    local p = M.palette()
    local st = item.state
    local ty = (r.y0 + r.y1) / 2 + dy
    local z = M.stepper_zones(r, g.pad_x, g.row_h, g.fontsize)
    local badge_fs = math.max(11, math.floor(g.fontsize * 0.76 + 0.5))
    local by0, by1 = ty - z.bh / 2, ty + z.bh / 2
    local in_row_y = my >= r.y0 and my <= r.y1

    local function draw_btn(box, glyph)
        local hov = in_row_y and mx >= box.x0 and mx <= box.x1
        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&H" .. (hov and p.acc or p.bd) .. "&\\alpha&H" .. M.alpha_hex(0.70 * fade) .. "&}")
        ass:draw_start()
        ass:round_rect_cw(box.x0 - 0.6, by0 - 0.6, box.x1 + 0.6, by1 + 0.6, 5.5)
        ass:draw_stop()

        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&H" .. (hov and p.acc or p.keycap) .. "&\\alpha&H"
            .. M.alpha_hex((hov and 0.96 or 0.90) * fade) .. "&}")
        ass:draw_start()
        ass:round_rect_cw(box.x0, by0, box.x1, by1, 5)
        ass:draw_stop()

        ass:new_event(); ass:pos((box.x0 + box.x1) / 2, ty); ass:an(5)
        ass:append("{\\blur0\\bord0\\1c&H" .. (hov and p.on_acc or p.fg) .. "&\\fs" .. g.fontsize
            .. "\\fn" .. host.user_opts.font .. "\\b1\\alpha&H" .. fa .. "&}")
        ass:append(glyph)
    end

    draw_btn(z.minus, "−")
    draw_btn(z.plus, "+")

    local vhov = in_row_y and mx >= z.val.x0 and mx <= z.val.x1
    local active_v = st.accent == true
    local show_reset = vhov and active_v

    if show_reset then
        -- High-contrast solid platinum pill with dark obsidian "Reset" text
        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&\\alpha&H" .. M.alpha_hex(0.96 * fade) .. "&}")
        ass:draw_start()
        ass:round_rect_cw(z.val.x0, by0, z.val.x1, by1, 5)
        ass:draw_stop()
    elseif active_v then
        -- Frosted platinum tint + crisp hairline border over obsidian mask
        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&\\alpha&H" .. M.alpha_hex(0.38 * fade) .. "&}")
        ass:draw_start()
        ass:round_rect_cw(z.val.x0 - 0.8, by0 - 0.8, z.val.x1 + 0.8, by1 + 0.8, 5.6)
        ass:draw_stop()

        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&H" .. p.bg .. "&\\alpha&H" .. M.alpha_hex(0.96 * fade) .. "&}")
        ass:draw_start()
        ass:round_rect_cw(z.val.x0, by0, z.val.x1, by1, 5)
        ass:draw_stop()

        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&\\alpha&H" .. M.alpha_hex(0.16 * fade) .. "&}")
        ass:draw_start()
        ass:round_rect_cw(z.val.x0, by0, z.val.x1, by1, 5)
        ass:draw_stop()
    else
        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&H" .. (vhov and p.hov or p.surf) .. "&\\alpha&H" .. M.alpha_hex((vhov and 0.95 or 0.72) * fade) .. "&}")
        ass:draw_start()
        ass:round_rect_cw(z.val.x0, by0, z.val.x1, by1, 5)
        ass:draw_stop()
    end

    local v_col = show_reset and p.on_acc or (active_v and p.fg or (vhov and p.fg or p.fg_dim))
    ass:new_event(); ass:pos((z.val.x0 + z.val.x1) / 2, ty); ass:an(5)
    ass:append("{\\blur0\\bord0\\1c&H" .. v_col .. "&\\fs" .. badge_fs
        .. "\\fn" .. host.user_opts.font .. ((active_v or show_reset) and "\\b1" or "\\b0") .. "\\alpha&H" .. fa .. "&}")
    ass:append(show_reset and "Reset" or st.text)

    local tx = g.x0 + g.pad_x
    local avail = math.max(24, (z.left_edge - 10) - tx)
    ass:new_event(); ass:pos(tx, ty); ass:an(4)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.fg .. "&\\fs" .. g.fontsize .. "\\fn" .. host.user_opts.font .. "\\alpha&H" .. fa .. "&}")
    ass:append(host.fit_text(item.label, avail, g.fontsize))
end

function M.stepper_click(item, r, g, mx, shift)
    local def = item and item.stepper_id and STEPPER_DEFS[item.stepper_id]
    if not def then return false end
    local z = M.stepper_zones(r, g.pad_x, g.row_h, g.fontsize)
    if mx >= z.minus.x0 and mx <= z.minus.x1 then def.step(-1, shift)
    elseif mx >= z.plus.x0 and mx <= z.plus.x1 then def.step(1, shift)
    elseif mx >= z.val.x0 and mx <= z.val.x1 then def.reset()
    else def.step(1, shift) end
    return true
end

function M.stepper_nudge(item, dir, big)
    local def = item and item.stepper_id and STEPPER_DEFS[item.stepper_id]
    if not def then return false end
    def.step(dir, big)
    return true
end

-- =============================================================================
-- Stay-Open Classification & Live State Refresh for adv_menu
-- =============================================================================
local KEEP_OPEN_CMDS = {
    ["script-binding qol/sub-delay-reset"] = true,
    ["script-binding qol/pic-reset"]       = true,
    ["script-binding qol/clip-set-a"]      = true,
    ["script-binding qol/clip-set-b"]      = true,
    ["script-binding qol/clip-clear-ab"]   = true,
    ["ab-loop"]                            = true,
}

function M.should_keep_open(item)
    if not item then return false end
    if item.stepper_id then return true end
    local st = item.state
    if st and (st.kind == "toggle" or st.kind == "radio" or st.kind == "stepper") then return true end
    if item.cmd and KEEP_OPEN_CMDS[norm_cmd(item.cmd)] then return true end
    return false
end

function M.refresh_adv_states(m)
    if not m or not m.items then return end
    for _, item in ipairs(m.items) do
        if item.stepper_id then
            item.state = M.stepper_state(item.stepper_id)
        elseif item.cmd then
            item.state = host.adv_menu_item_state(item.cmd)
        elseif item.group then
            item.state = host.adv_menu_group_state(item.group.name)
            item.label = item.group.name
        end
    end
end

-- =============================================================================
-- Smart Anchored CC Track Popover Extensions & Track Metadata Badges
-- =============================================================================
local CODEC_LABELS = {
    eac3 = "EAC3", ac3 = "AC3", aac = "AAC", opus = "OPUS", flac = "FLAC",
    dts = "DTS", truehd = "TrueHD", mp3 = "MP3", vorbis = "OGG",
    alac = "ALAC", mlp = "MLP", wmav2 = "WMA",
    subrip = "SRT", srt = "SRT", ass = "ASS", ssa = "SSA",
    webvtt = "VTT", vtt = "VTT", mov_text = "TX3G",
    microdvd = "SUB", mpl2 = "SUB", sami = "SMI",
    hdmv_pgs_subtitle = "PGS", dvd_subtitle = "VOB", dvb_subtitle = "DVB",
    hevc = "HEVC", h265 = "HEVC", h264 = "H264", avc = "H264",
    av1 = "AV1", vp9 = "VP9", mpeg2video = "MPEG2",
}

local function format_codec_short(codec)
    local c = tostring(codec or ""):lower()
    if c == "" then return nil end
    if CODEC_LABELS[c] then return CODEC_LABELS[c] end
    if c:sub(1, 4) == "pcm_" then return "PCM" end
    if #c <= 6 then return c:upper() end
    return nil
end

local function format_channels_short(ch)
    local n = tonumber(ch)
    if not n or n <= 0 then return nil end
    if n == 8 then return "7.1"
    elseif n == 6 then return "5.1"
    elseif n == 2 then return "2.0"
    elseif n == 1 then return "1.0"
    end
    return tostring(n) .. "ch"
end

function M.track_meta_badge(ttype, track, title_str)
    if type(track) ~= "table" then return nil end
    local parts = {}
    local tlow = tostring(title_str or ""):lower()
    local codec = format_codec_short(track.codec)
    if ttype == "audio" then
        local ch = format_channels_short(track["demux-channel-count"])
        if ch and not tlow:find(ch, 1, true) then parts[#parts + 1] = ch end
        if codec and not tlow:find(codec:lower(), 1, true) then parts[#parts + 1] = codec end
        if track.default then parts[#parts + 1] = "DEF" end
    elseif ttype == "sub" then
        if codec then parts[#parts + 1] = codec end
        if track.external then parts[#parts + 1] = "EXT" end
        if track.forced and not tlow:find("forced", 1, true) then parts[#parts + 1] = "FORCED" end
        if track["hearing-impaired"] and not tlow:find("sdh", 1, true) then parts[#parts + 1] = "SDH" end
        if track.default and not track.forced and not track.external then parts[#parts + 1] = "DEF" end
    elseif ttype == "video" then
        local vh = tonumber(track["demux-h"])
        if vh and vh > 0 then parts[#parts + 1] = tostring(vh) .. "p" end
        if codec then parts[#parts + 1] = codec end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, " · ")
end

local BARE_SUB_EXTS = {
    srt = true, ass = true, ssa = true, vtt = true,
    sub = true, sup = true, idx = true, smi = true,
}

local EXT_LANG_TOKENS = {
    english = "en", eng = "en",
    spanish = "es", espanol = "es", spa = "es",
    japanese = "ja", jpn = "ja",
    korean = "ko", kor = "ko",
    french = "fr", francais = "fr", fre = "fr", fra = "fr",
    german = "de", deutsch = "de", ger = "de", deu = "de",
    italian = "it", italiano = "it", ita = "it",
    portuguese = "pt", por = "pt", pob = "pt-BR", brazilian = "pt-BR",
    russian = "ru", rus = "ru",
    chinese = "zh", mandarin = "zh", chi = "zh", zho = "zh",
    arabic = "ar", ara = "ar",
    hindi = "hi", hin = "hi",
    dutch = "nl", nederlands = "nl", dut = "nl", nld = "nl",
    polish = "pl", polski = "pl", pol = "pl",
    turkish = "tr", tur = "tr",
    swedish = "sv", swe = "sv",
    indonesian = "id", ind = "id",
    vietnamese = "vi", vie = "vi",
    thai = "th", tha = "th",
    ukrainian = "uk", ukr = "uk",
    czech = "cs", cze = "cs", ces = "cs",
    greek = "el", gre = "el", ell = "el",
    hebrew = "he", heb = "he",
    hungarian = "hu", hun = "hu",
    finnish = "fi", fin = "fi",
    norwegian = "no", nor = "no",
    danish = "da", dan = "da",
    romanian = "ro", rum = "ro", ron = "ro",
}

local EXT_LANG2_SUFFIX = {
    en = "en", es = "es", ja = "ja", ko = "ko", fr = "fr", de = "de",
    it = "it", pt = "pt", ru = "ru", zh = "zh", ar = "ar", nl = "nl",
    pl = "pl", tr = "tr", sv = "sv", id = "id", vi = "vi", th = "th",
    uk = "uk", cs = "cs", el = "el", he = "he", hu = "hu", fi = "fi",
    no = "no", da = "da", ro = "ro",
}

function M.is_bare_sub_ext(title)
    local t = tostring(title or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    return BARE_SUB_EXTS[t] == true
end

-- Infer language code + clean descriptive tags for external subtitles when mpv leaves track.lang nil
-- e.g. "Subs/English.srt" -> "en", ""
--      "Subs/SDH.eng.HI.srt" -> "en", "SDH"
--      "Subs/Latin American.spa.srt" -> "es", "Latin America"
--      "Subs/Forced.eng.srt" -> "en", "Forced"
--      "Hokum.2026...-[YTS.BZ].srt" (raw_title=="srt") -> nil, ""
function M.infer_external_sub_info(ext_path, raw_title)
    local s = tostring(ext_path or "")
    local bare_ext = M.is_bare_sub_ext(raw_title)
    if s == "" then return nil, bare_ext and "" or (raw_title or "") end
    -- Unwrap archive://.../file.zip|inner/path.srt
    local inner = s:match("|(.+)$")
    if inner then s = inner end
    s = s:gsub("\\", "/")
    local base = (s:match("([^/]+)$") or s):gsub("%.[^%.]+$", "")
    local low = base:lower()

    local lang = nil
    local tags = {}
    local function has_tok(tok)
        return low:find("%f[%a]" .. tok .. "%f[%A]") ~= nil
    end

    -- Multi-word regional hints first
    if low:find("latin%s*american") or has_tok("latino") or has_tok("latam") then
        lang = "es"
        tags[#tags + 1] = "Latin America"
    elseif low:find("brazil") or low:find("pt[%._%-]br") then
        lang = "pt-BR"
    elseif low:find("traditional") and (has_tok("chinese") or has_tok("chi") or has_tok("zho") or has_tok("zht")) then
        lang = "zh"
        tags[#tags + 1] = "Traditional"
    elseif low:find("simplified") and (has_tok("chinese") or has_tok("chi") or has_tok("zho")) then
        lang = "zh"
        tags[#tags + 1] = "Simplified"
    end

    if not lang then
        for word in low:gmatch("[a-z]+") do
            if EXT_LANG_TOKENS[word] then
                lang = EXT_LANG_TOKENS[word]
                break
            end
        end
    end
    if not lang then
        -- Check trailing .en / .es / .fr style 2-letter tag right before extension
        local tail2 = low:match("[%._%- ]([a-z][a-z])$")
        if tail2 and EXT_LANG2_SUFFIX[tail2] then
            lang = EXT_LANG2_SUFFIX[tail2]
        end
    end

    if has_tok("sdh") or low:find("hearing%s*impaired") or (lang and has_tok("hi") and lang ~= "hi") then
        tags[#tags + 1] = "SDH"
    end
    if has_tok("forced") then
        tags[#tags + 1] = "Forced"
    end
    if has_tok("commentary") then
        tags[#tags + 1] = "Commentary"
    end
    if has_tok("signs") and has_tok("songs") then
        tags[#tags + 1] = "Signs & Songs"
    end

    local tag_str = table.concat(tags, " · ")
    if lang then
        return lang, tag_str
    end
    if bare_ext then
        -- Video-matching untagged .srt (e.g. Movie.2026-[YTS].srt): let caller use crisp "Subtitle N"
        return nil, tag_str
    end
    return nil, (raw_title and raw_title ~= "" and raw_title or M.clean_external_sub_label(ext_path) or "")
end

function M.clean_external_sub_label(ext_path)
    local s = tostring(ext_path or "")
    if s == "" then return nil end
    s = s:gsub("\\", "/")
    local name = s:match("([^/]+)$") or s
    name = name:gsub("%.[^%.]+$", "")
    name = name:gsub("_", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    return name
end

function M.track_badge_width(badge, fontsize)
    if not badge or badge == "" then return 0 end
    local bfs = math.max(10, math.floor((fontsize or 18) * 0.64 + 0.5))
    return host.text_width(badge, bfs) + 12
end

function M.draw_track_badge(ass, badge, right_x, cy, fontsize, selected, hovered, fade, p)
    if not badge or badge == "" then return 0 end
    p = p or M.palette()
    local bfs = math.max(10, math.floor((fontsize or 18) * 0.64 + 0.5))
    local bw = host.text_width(badge, bfs) + 12
    local bh = bfs + 6
    local x0 = right_x - bw
    local y0 = cy - bh / 2
    local bg_op = (selected or hovered) and 0.14 or 0.08
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&HFFFFFF&\\alpha&H" .. M.alpha_hex(bg_op * fade) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(x0, y0, right_x, y0 + bh, 4)
    ass:draw_stop()
    local col = (selected or hovered) and p.fg_dim or p.fg_muted
    ass:new_event(); ass:pos(x0 + bw / 2, cy); ass:an(5)
    ass:append("{\\blur0\\bord0\\1c&H" .. col .. "&\\fs" .. bfs
        .. "\\fn" .. host.user_opts.font .. "\\b0\\fsp0.2\\alpha&H" .. M.alpha_hex(fade) .. "&}")
    ass:append(badge)
    return bw
end

function M.build_sub_track_footer()
    local is_windows = package.config:sub(1, 1) == "\\"
    local load_cmd = is_windows and "script-message-to dialog open add-sub" or "script-binding qol/load-sub"
    local auto_on = mp.get_property_bool("user-data/qol/auto-find-subs", false)
    return {
        {
            action = true,
            cmd = "script-binding qol/sub-search",
            full = "Search Subtitles Online...",
            accent_label = true,
        },
        {
            action = true,
            keep_open = true,
            cmd = "script-binding qol/toggle-auto-sub",
            full = "Auto-Find Missing Subs",
            toggle_prop = "user-data/qol/auto-find-subs",
            toggle_on = auto_on,
        },
        {
            action = true,
            cmd = load_cmd,
            full = "Load Subtitle File...",
        },
    }
end

function M.append_sub_track_actions(items)
    items[#items + 1] = { sep = true }
    for _, it in ipairs(M.build_sub_track_footer()) do
        items[#items + 1] = it
    end
end

function M.refresh_track_action_states(m)
    if not m then return end
    for _, list in ipairs({ m.items, m.footer }) do
        if type(list) == "table" then
            for _, it in ipairs(list) do
                if it.toggle_prop then
                    it.toggle_on = mp.get_property_bool(it.toggle_prop, false)
                end
            end
        end
    end
end

function M.track_action_width(item, fontsize)
    if item.sep then return 0 end
    local w = host.text_width(item.full or "", fontsize)
    if item.toggle_prop then w = w + 18 + 36 end
    return w
end

function M.render_track_action(ass, item, r, g, dy, fade, fa)
    local p = M.palette()
    local ty = (r.y0 + r.y1) / 2 + dy
    if item.sep then
        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&HFFFFFF&\\alpha&H" .. M.alpha_hex(0.10 * fade) .. "&}")
        ass:draw_start()
        ass:rect_cw(r.x0 + 10, ty, r.x1 - 10, ty + 1)
        ass:draw_stop()
        return
    end
    local tx = g.x0 + g.pad_x
    local avail = r.x1 - tx - 4
    if item.toggle_prop then
        local sw = M.draw_switch(ass, r.x1 - g.pad_x + 4, ty, item.toggle_on == true, fade, false, p)
        avail = math.max(20, (r.x1 - g.pad_x + 4 - sw - 10) - tx)
    end
    local lcol = item.accent_label and p.acc or p.fg
    ass:new_event(); ass:pos(tx, ty); ass:an(4)
    ass:append("{\\blur0\\bord0\\1c&H" .. lcol .. "&\\fs" .. g.fontsize
        .. "\\fn" .. host.user_opts.font .. (item.accent_label and "\\b1" or "\\b0") .. "\\alpha&H" .. fa .. "&}")
    ass:append(host.fit_text(item.full or "", avail, g.fontsize))
end

-- =============================================================================
-- Native Cinema Idle Canvas (drawn cleanly inside ModernX's render_idle_logo)
-- =============================================================================
function M.render_idle_canvas(ass)
    local pw = host.osc_param.playresx or 1280
    local ph = host.osc_param.playresy or 720
    if pw <= 0 or ph <= 0 then return end
    local p = M.palette()
    local cx = pw / 2
    local cy = ph * 0.43
    local ey = cy - 30
    local r = 30

    -- Soft cool-silver studio ambient halo behind the obsidian aperture emblem
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur34\\bord0\\1c&H" .. p.acc .. "&\\alpha&H" .. M.alpha_hex(0.18) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(cx - r - 10, ey - r - 10, cx + r + 10, ey + r + 10, r + 10)
    ass:draw_stop()

    -- Minimal cinema aperture emblem (rounded obsidian badge + luminous platinum play triangle)
    M.draw_glass_card(ass, cx - r, ey - r, cx + r, ey + r, 16, 1.0, p)

    -- Crisp vector play triangle inside emblem (scale-safe assdraw primitives)
    local tx, ty = cx + 2, ey
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&\\alpha&H00&}")
    ass:draw_start()
    ass:move_to(tx - 9, ty - 11)
    ass:line_to(tx + 12, ty)
    ass:line_to(tx - 9, ty + 11)
    ass:draw_stop()

    -- Wordmark
    ass:new_event(); ass:pos(cx, cy + 24); ass:an(5)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.fg .. "&\\fs27\\fn" .. host.user_opts.font .. "\\b1\\fsp1.6\\alpha&H06&}")
    ass:append("mpv-notty")

    -- Quiet cinema subtitle
    ass:new_event(); ass:pos(cx, cy + 50); ass:an(5)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.fg_dim .. "&\\fs12\\fn" .. host.user_opts.font .. "\\alpha&H30&}")
    ass:append("Drop media, folders, or stream URLs anywhere to play")

    -- Quiet recessed keycap shortcut bar
    local hints = {
        { key = "Ctrl+O", label = "Open" },
        { key = "Ctrl+V", label = "URL" },
        { key = "h",      label = "Recent" },
        { key = "Ctrl+K", label = "Palette" },
    }
    local fs_k, fs_l = 11, 12
    local gap_kl = 6
    local sep_w = 22
    local total_w = 0
    local widths = {}
    for i, h in ipairs(hints) do
        local kw = math.max(22, math.floor(host.text_width(h.key, fs_k) + 12))
        local lw = math.floor(host.text_width(h.label, fs_l))
        widths[i] = { kw = kw, lw = lw }
        total_w = total_w + kw + gap_kl + lw
        if i < #hints then total_w = total_w + sep_w end
    end

    local ky = cy + 82
    local cur_x = cx - total_w / 2
    for i, h in ipairs(hints) do
        local m = widths[i]
        M.draw_keycap(ass, cur_x + m.kw, ky, h.key, 0.88, p)
        cur_x = cur_x + m.kw + gap_kl
        ass:new_event(); ass:pos(cur_x, ky); ass:an(4)
        ass:append("{\\blur0\\bord0\\1c&H" .. p.fg_muted .. "&\\fs" .. fs_l .. "\\fn" .. host.user_opts.font .. "\\alpha&H18&}")
        ass:append(h.label)
        cur_x = cur_x + m.lw
        if i < #hints then
            ass:new_event(); ass:pos(cur_x + sep_w / 2, ky); ass:an(5)
            ass:append("{\\blur0\\bord0\\1c&H" .. p.fg_muted .. "&\\fs12\\fn" .. host.user_opts.font .. "\\alpha&H50&}")
            ass:append("·")
            cur_x = cur_x + sep_w
        end
    end
end

-- =============================================================================
-- Sleek Frosted Glass Volume HUD (replaces harsh black-outlined volume bar)
-- =============================================================================
function M.render_volume_hud(ass, cur_vol, vol_max, muted, icon_glyph, iconfont)
    local p = M.palette()
    local is_vert = (host.user_opts.volume_bar_orientation == "vertical")
    local pw = host.osc_param.playresx or 1280
    local ph = host.osc_param.playresy or 720
    local frac = math.max(0, math.min(1, (cur_vol or 0) / math.max(1, vol_max or 100)))
    local txt = muted and "Muted" or (tostring(math.floor((cur_vol or 0) + 0.5)) .. "%")

    if is_vert then
        local cw, ch = 56, 224
        local margin = 22
        local x0 = (host.user_opts.volume_bar_position == "left") and margin or (pw - cw - margin)
        local y0 = (ph - ch) / 2
        local cx = x0 + cw / 2

        M.draw_glass_card(ass, x0, y0, x0 + cw, y0 + ch, 15, 1.0, p)

        -- Top percentage text (clean borderless)
        ass:new_event(); ass:pos(cx, y0 + 20); ass:an(5)
        ass:append("{\\blur0\\bord0\\1c&H" .. (muted and p.warn or p.fg) .. "&\\fs13\\fn" .. host.user_opts.font .. "\\b1}")
        ass:append(txt)

        -- Track
        local tw = 6
        local tx0, tx1 = cx - tw / 2, cx + tw / 2
        local ty0, ty1 = y0 + 38, y0 + ch - 40
        local th = ty1 - ty0
        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&H" .. p.surf .. "&\\alpha&H20&}")
        ass:draw_start()
        ass:round_rect_cw(tx0, ty0, tx1, ty1, tw / 2)
        ass:draw_stop()

        -- Fill
        local fh = th * frac
        if fh > 1 and not muted then
            ass:new_event(); ass:pos(0, 0); ass:an(7)
            ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&}")
            ass:draw_start()
            ass:round_rect_cw(tx0, ty1 - math.max(tw, fh), tx1, ty1, tw / 2)
            ass:draw_stop()
        end

        -- Bottom icon
        ass:new_event(); ass:pos(cx, y0 + ch - 21); ass:an(5)
        ass:append("{\\blur0\\bord0\\1c&H" .. (muted and p.warn or p.fg_dim) .. "&\\fs20\\fn" .. iconfont .. "}")
        ass:append(icon_glyph)
    else
        local cw, ch = 260, 44
        local x0 = (pw - cw) / 2
        local y0 = (host.user_opts.volume_bar_position == "top") and 28 or (ph - ch - 110)
        local cy = y0 + ch / 2

        M.draw_glass_card(ass, x0, y0, x0 + cw, y0 + ch, 14, 1.0, p)

        ass:new_event(); ass:pos(x0 + 22, cy); ass:an(5)
        ass:append("{\\blur0\\bord0\\1c&H" .. (muted and p.warn or p.fg_dim) .. "&\\fs20\\fn" .. iconfont .. "}")
        ass:append(icon_glyph)

        local tx0, tx1 = x0 + 42, x0 + cw - 54
        local th = 6
        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&H" .. p.surf .. "&\\alpha&H20&}")
        ass:draw_start()
        ass:round_rect_cw(tx0, cy - th / 2, tx1, cy + th / 2, th / 2)
        ass:draw_stop()

        local fw = (tx1 - tx0) * frac
        if fw > 1 and not muted then
            ass:new_event(); ass:pos(0, 0); ass:an(7)
            ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&}")
            ass:draw_start()
            ass:round_rect_cw(tx0, cy - th / 2, tx0 + math.max(th, fw), cy + th / 2, th / 2)
            ass:draw_stop()
        end

        ass:new_event(); ass:pos(x0 + cw - 14, cy); ass:an(6)
        ass:append("{\\blur0\\bord0\\1c&H" .. (muted and p.warn or p.fg) .. "&\\fs13\\fn" .. host.user_opts.font .. "\\b1}")
        ass:append(txt)
    end
end

-- =============================================================================
-- Sleek Frosted Glass Seek HUD (replaces legacy raw seek tube, clear of subs)
-- =============================================================================
function M.render_seek_hud(ass, pct, delta, icon_glyph, iconfont, cur_time)
    local p = M.palette()
    local pw = host.osc_param.playresx or 1280
    local ph = host.osc_param.playresy or 720
    local frac = math.max(0, math.min(1, pct or 0))
    local cw, ch = 344, 44
    local x0 = (pw - cw) / 2
    local pos_opt = host.user_opts.seek_bar_position or "bottom"
    local y0
    if pos_opt == "top" then
        y0 = 28
    elseif pos_opt == "center" then
        y0 = (ph - ch) / 2
    else
        -- Positioned cleanly above 1-2 line subtitles (matching horizontal Volume HUD)
        y0 = ph - ch - 108
    end
    local cy = y0 + ch / 2

    M.draw_glass_card(ass, x0, y0, x0 + cw, y0 + ch, 14, 1.0, p)

    -- Left seek icon & delta badge
    local has_delta = delta ~= nil and math.abs(delta) > 0
    local delta_txt = has_delta and ((delta > 0 and "+" or "-") .. tostring(math.floor(math.abs(delta) + 0.5)) .. "s") or ""
    if has_delta then
        ass:new_event(); ass:pos(x0 + 22, cy); ass:an(5)
        ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&\\fs18\\fn" .. iconfont .. "}")
        ass:append(icon_glyph or "")

        ass:new_event(); ass:pos(x0 + 36, cy); ass:an(4)
        ass:append("{\\blur0\\bord0\\1c&H" .. p.fg .. "&\\fs13\\fn" .. host.user_opts.font .. "\\b1}")
        ass:append(delta_txt)
    end

    -- Format current timestamp on right
    local t = math.max(0, tonumber(cur_time) or 0)
    local h = math.floor(t / 3600)
    local m = math.floor((t % 3600) / 60)
    local s = math.floor(t % 60)
    local time_txt = h > 0 and string.format("%d:%02d:%02d", h, m, s) or string.format("%02d:%02d", m, s)
    local time_w = math.floor(host.text_width(time_txt, 12))

    ass:new_event(); ass:pos(x0 + cw - 14, cy); ass:an(6)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.fg_dim .. "&\\fs12\\fn" .. host.user_opts.font .. "}")
    ass:append(time_txt)

    -- Center progress bar track + platinum fill
    local tx0 = has_delta and (x0 + 78) or (x0 + 16)
    local tx1 = x0 + cw - 24 - time_w
    local th = 6
    if tx1 > tx0 + 20 then
        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&H" .. p.surf .. "&\\alpha&H20&}")
        ass:draw_start()
        ass:round_rect_cw(tx0, cy - th / 2, tx1, cy + th / 2, th / 2)
        ass:draw_stop()

        local fw = (tx1 - tx0) * frac
        if fw > 1 then
            ass:new_event(); ass:pos(0, 0); ass:an(7)
            ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&}")
            ass:draw_start()
            ass:round_rect_cw(tx0, cy - th / 2, tx0 + math.max(th, fw), cy + th / 2, th / 2)
            ass:draw_stop()
        end
    end
end

-- =============================================================================
-- v2.1.0: OP/ED Seekbar Bands, Interactive Skip Intro Pill & Hold-Speed HUD
-- =============================================================================
local skip_seg_raw, skip_seg_cache = nil, nil
local active_skip_raw, active_skip_cache = nil, nil
M._skip_pill_hit = nil

local function read_skip_segments()
    local raw = mp.get_property_native("user-data/qol/skip-segments")
    if type(raw) ~= "string" or raw == "" then
        skip_seg_raw, skip_seg_cache = nil, nil
        return nil
    end
    if raw ~= skip_seg_raw then
        skip_seg_raw = raw
        local parsed = utils.parse_json(raw)
        skip_seg_cache = (type(parsed) == "table") and parsed or nil
    end
    return skip_seg_cache
end

local function read_active_skip()
    local raw = mp.get_property_native("user-data/qol/active-skip")
    if type(raw) ~= "string" or raw == "" then
        active_skip_raw, active_skip_cache = nil, nil
        return nil
    end
    if raw ~= active_skip_raw then
        active_skip_raw = raw
        local parsed = utils.parse_json(raw)
        active_skip_cache = (type(parsed) == "table" and parsed.stop) and parsed or nil
    end
    return active_skip_cache
end

function M.draw_skip_ranges(element, elem_ass, get_slider_pos_fn)
    local dur = mp.get_property_number("duration", 0)
    if not dur or dur <= 0 then return end
    local segs = read_skip_segments()
    if not segs or #segs == 0 then return end
    local slider_lo = element.layout.slider
    local elem_geo = element.layout.geometry
    for _, seg in ipairs(segs) do
        local s = tonumber(seg.start)
        local e = tonumber(seg.stop)
        if s and e and e > s then
            local s_pct = math.max(0, math.min(100, (s / dur) * 100))
            local e_pct = math.max(0, math.min(100, (e / dur) * 100))
            local px0 = get_slider_pos_fn(element, s_pct)
            local px1 = get_slider_pos_fn(element, e_pct)
            if px1 > px0 + 1 then
                -- Cool indigo-silver for OP/Intro/Recap; muted slate-amber for ED/Credits/Preview
                local is_op = (seg.kind == "intro" or seg.kind == "recap")
                local col_bgr = is_op and "E8937C" or "7AA3B8"
                local alpha = is_op and "68" or "74"
                elem_ass:draw_stop()
                elem_ass:merge(element.style_ass)
                elem_ass:append("{\\1c&H" .. col_bgr .. "&\\alpha&H" .. alpha .. "&}")
                elem_ass:merge(element.static_ass)
                elem_ass:rect_cw(px0, slider_lo.gap - 0.8, px1, elem_geo.h - slider_lo.gap + 0.8)
            end
        end
    end
end

local function compute_skip_pill_geom(seg, osc_visible)
    if not seg then return nil end
    local pw = host.osc_param.playresx or 1280
    local ph = host.osc_param.playresy or 720
    if pw <= 0 or ph <= 0 then return nil end
    local lbl = tostring(seg.label or "Skip Intro")
    local fs = 14
    local lbl_w = math.floor(host.text_width(lbl, fs))
    local key_w = 22
    local close_w = 24
    local pill_h = 38
    local pad_l = 14
    local pill_w = pad_l + lbl_w + 10 + key_w + 10 + 1 + 6 + close_w + 8
    local x1 = pw - 24
    local x0 = x1 - pill_w
    local y1 = osc_visible and (ph - 134) or (ph - 82)
    local y0 = y1 - pill_h
    local cx1 = x1 - 7
    local cx0 = cx1 - close_w
    return {
        lbl = lbl, fs = fs, lbl_w = lbl_w, key_w = key_w, pad_l = pad_l,
        x0 = x0, y0 = y0, x1 = x1, y1 = y1, cy = (y0 + y1) / 2,
        box = { x0 = x0, y0 = y0, x1 = x1, y1 = y1 },
        close = { x0 = cx0, y0 = y0 + 7, x1 = cx1, y1 = y1 - 7 },
    }
end

M._skip_pill_section_enabled = false

function M.has_skip_pill()
    return M._skip_pill_hit ~= nil or (read_active_skip() ~= nil and not mp.get_property_bool("idle-active", true))
end

function M.skip_pill_box(osc_visible)
    if mp.get_property_bool("idle-active", true) then return nil end
    local seg = read_active_skip()
    if not seg then return nil end
    local g = compute_skip_pill_geom(seg, osc_visible == true)
    return g and g.box or nil
end

function M.render_skip_pill(ass, osc_visible, suppress)
    if suppress or mp.get_property_bool("idle-active", true) then
        M._skip_pill_hit = nil
        return
    end
    local g = compute_skip_pill_geom(read_active_skip(), osc_visible)
    if not g then
        M._skip_pill_hit = nil
        return
    end
    local p = M.palette()
    local x0, y0, x1, y1, cy = g.x0, g.y0, g.x1, g.y1, g.cy
    local box, cbox = g.box, g.close
    local cx0 = cbox.x0
    local mx, my = host.get_virt_mouse_pos()
    local over_close = mx >= cbox.x0 and mx <= cbox.x1 and my >= cbox.y0 and my <= cbox.y1
    local over_body = (not over_close) and mx >= box.x0 and mx <= box.x1 and my >= box.y0 and my <= box.y1

    M._skip_pill_hit = { box = box, close = cbox }

    M.draw_glass_card(ass, x0, y0, x1, y1, 10, 1.0, p)

    -- Subtle hover highlight across main action zone
    if over_body then
        ass:new_event(); ass:pos(0, 0); ass:an(7)
        ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&\\alpha&H" .. M.alpha_hex(0.14) .. "&}")
        ass:draw_start()
        ass:round_rect_cw(x0 + 2, y0 + 2, cx0 - 8, y1 - 2, 8)
        ass:draw_stop()
    end

    -- Left accent bar
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&\\alpha&H" .. M.alpha_hex(over_body and 1.0 or 0.85) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(x0 + 4, cy - 9, x0 + 6.8, cy + 9, 1.4)
    ass:draw_stop()

    -- Label
    ass:new_event(); ass:pos(x0 + g.pad_l, cy); ass:an(4)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.fg .. "&\\fs" .. g.fs .. "\\fn" .. host.user_opts.font .. "\\b1}")
    ass:append(g.lbl)

    -- Recessed 'k' keycap
    M.draw_keycap(ass, x0 + g.pad_l + g.lbl_w + 10 + g.key_w, cy, "k", 0.92, p)

    -- Divider before dismiss ×
    local div_x = cx0 - 6
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&HFFFFFF&\\alpha&H" .. M.alpha_hex(0.12) .. "&}")
    ass:draw_start()
    ass:rect_cw(div_x, y0 + 9, div_x + 1, y1 - 9)
    ass:draw_stop()

    -- Dismiss × button
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. (over_close and p.hov or p.surf) .. "&\\alpha&H" .. M.alpha_hex(over_close and 0.95 or 0.55) .. "&}")
    ass:draw_start()
    ass:round_rect_cw(cbox.x0, cbox.y0, cbox.x1, cbox.y1, 6)
    ass:draw_stop()

    ass:new_event(); ass:pos((cbox.x0 + cbox.x1) / 2, cy); ass:an(5)
    ass:append("{\\blur0\\bord0\\1c&H" .. (over_close and p.fg or p.fg_dim) .. "&\\fs15\\fn" .. host.user_opts.font .. "}")
    ass:append("×")
end

function M.handle_skip_pill_event(source, what, mx, my, osc_visible)
    local hit = M._skip_pill_hit
    if not hit then
        local seg = read_active_skip()
        local g = seg and compute_skip_pill_geom(seg, osc_visible == true) or nil
        if not g then return false end
        hit = { box = g.box, close = g.close }
    end
    local b = hit.box
    local inside = mx >= b.x0 and mx <= b.x1 and my >= b.y0 and my <= b.y1
    if not inside then return false end
    if source == "mouse_move" then
        host.request_tick()
        -- While OSC is hidden, swallow mouse_move over the lowered pill so show_osc()
        -- does not teleport the pill upward out from under the cursor.
        return not osc_visible
    end
    if source == "mbtn_left" then
        if what == "up" then
            local c = hit.close
            if mx >= c.x0 and mx <= c.x1 and my >= c.y0 and my <= c.y1 then
                mp.commandv("script-message-to", "qol", "dismiss-active-skip")
            else
                mp.commandv("script-message-to", "qol", "skip-active-segment")
            end
        end
        return true
    end
    return false
end

function M.render_speed_hold_hud(ass)
    local spd = mp.get_property_native("user-data/qol/speed-hold")
    if type(spd) ~= "string" or spd == "" then return end
    local pw = host.osc_param.playresx or 1280
    if pw <= 0 then return end
    local p = M.palette()
    local txt = "▶▶  " .. spd
    local fs = 14
    local tw = math.floor(host.text_width(txt, fs))
    local cw = math.max(92, tw + 28)
    local ch = 34
    local x0 = math.floor((pw - cw) / 2 + 0.5)
    local y0 = 24
    local cy = y0 + ch / 2

    M.draw_glass_card(ass, x0, y0, x0 + cw, y0 + ch, 17, 1.0, p)

    ass:new_event(); ass:pos(x0 + cw / 2, cy); ass:an(5)
    ass:append("{\\blur0\\bord0\\1c&H" .. p.acc .. "&\\fs" .. fs .. "\\fn" .. host.user_opts.font .. "\\b1}")
    ass:append(txt)
end

return M
