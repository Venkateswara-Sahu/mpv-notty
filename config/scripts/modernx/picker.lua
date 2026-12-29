-- =============================================================================
-- picker.lua — Native ModernX Unified Glass Picker & Command Palette
--   Crafted to match mpv-notty's Studio Obsidian & Platinum design system:
--   • Soft ambient drop shadow + subtle top rim sheen + signature left accent bar
--   • Vector search icon + live match counter + recessed keycaps + capsule switches
--   • Online Subtitles: editable title pill, language chips, live click-to-preview
--   • Recently Watched: mini rounded progress bars beside timestamps
-- =============================================================================

local mp = require("mp")
local utils = require("mp.utils")
local menu_ext = require("menu_ext")

local P = {}
local host = nil

local cur = nil
local fading = nil
local is_windows = package.config:sub(1, 1) == "\\"

local SUB_LANG_CHIPS = {
    { code = "",    label = "Auto" },
    { code = "eng", label = "EN" },
    { code = "spa", label = "ES" },
    { code = "hin", label = "HI" },
    { code = "jpn", label = "JA" },
    { code = "fre", label = "FR" },
    { code = "ger", label = "DE" },
    { code = "pob", label = "PT" },
    { code = "kor", label = "KO" },
    { code = "ara", label = "AR" },
}

local PICKER_KEYS = {
    "mx-pk-esc", "mx-pk-up", "mx-pk-down", "mx-pk-pgup", "mx-pk-pgdn",
    "mx-pk-home", "mx-pk-end", "mx-pk-wheelup", "mx-pk-wheeldown",
    "mx-pk-enter", "mx-pk-kpenter", "mx-pk-bs", "mx-pk-ctrlu", "mx-pk-space", "mx-pk-any",
}

function P.init(ctx)
    host = ctx
    mp.set_property_bool("user-data/modernx/picker-ready", true)
end

function P.is_open() return cur ~= nil end
function P.is_animating() return cur ~= nil or fading ~= nil end

local function trim(s)
    return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function ass_escape(s)
    s = tostring(s or "")
    s = s:gsub("\\", "\\\\"):gsub("{", "\\{"):gsub("}", "\\}")
    s = s:gsub("^ ", "\\h"):gsub(" $", "\\h")
    return s
end

local function utf8_pop(s)
    local n = #s
    if n == 0 then return "" end
    local i = n
    while i > 1 and s:byte(i) >= 0x80 and s:byte(i) < 0xC0 do i = i - 1 end
    return s:sub(1, i - 1)
end

local function fmt_time(sec)
    if not sec or sec < 0 then sec = 0 end
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = math.floor(sec % 60)
    return h > 0 and string.format("%d:%02d:%02d", h, m, s) or string.format("%02d:%02d", m, s)
end

local function draw_rect(ass, x0, y0, x1, y1, r, col_bgr, op)
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. col_bgr .. "&\\alpha&H" .. menu_ext.alpha_hex(op) .. "&}")
    ass:draw_start()
    local rad = math.max(0, math.min(r or 0, (x1 - x0) / 2, (y1 - y0) / 2))
    ass:round_rect_cw(x0, y0, x1, y1, rad)
    ass:draw_stop()
end

local function draw_text(ass, x, y, an, str, fs, col_bgr, op, bold)
    ass:new_event(); ass:pos(x, y); ass:an(an)
    ass:append("{\\blur0\\bord0\\1c&H" .. col_bgr .. "&\\alpha&H" .. menu_ext.alpha_hex(op)
        .. "&\\fs" .. fs .. "\\fn" .. host.user_opts.font .. (bold and "\\b1" or "\\b0") .. "}")
    ass:append(ass_escape(str))
end

-- Crisp vector magnifying glass icon (scale-safe assdraw primitives, pure fill)
local function draw_search_icon(ass, cx, cy, col_bgr, fade)
    local x, y = cx - 1.5, cy - 1.5
    local ro, ri = 5.4, 3.6
    ass:new_event(); ass:pos(0, 0); ass:an(7)
    ass:append("{\\blur0\\bord0\\1c&H" .. col_bgr .. "&\\alpha&H" .. menu_ext.alpha_hex(0.88 * fade) .. "&}")
    ass:draw_start()
    -- Hollow ring via outer CW + inner CCW circle cutout (avoids libass \bord on \p)
    ass:round_rect_cw(x - ro, y - ro, x + ro, y + ro, ro)
    ass:round_rect_ccw(x - ri, y - ri, x + ri, y + ri, ri)
    -- Angled handle
    ass:move_to(x + 3.1, y + 4.4)
    ass:line_to(x + 4.4, y + 3.1)
    ass:line_to(x + 8.2, y + 6.9)
    ass:line_to(x + 6.9, y + 8.2)
    ass:draw_stop()
end

local function filter_items(m)
    local q = trim(m.filter or ""):lower()
    if q == "" or m.input_mode then
        m.filtered = m.items
    else
        local out = {}
        for _, it in ipairs(m.items) do
            local hay = (tostring(it.label or "") .. " " .. tostring(it.category or "") .. " " .. tostring(it.badge or "") .. " " .. tostring(it.keycap or "") .. " " .. tostring(it.keywords or "")):lower()
            if hay:find(q, 1, true) then out[#out + 1] = it end
        end
        m.filtered = out
    end
    if #m.filtered == 0 then
        m.selected, m.scroll = 0, 0
    else
        local max_vis = m.max_vis or 10
        local max_s = math.max(0, #m.filtered - max_vis)
        m.selected = math.max(1, math.min(m.selected or 1, #m.filtered))
        m.scroll = math.max(0, math.min(max_s, m.scroll or 0))
    end
end

local function unbind_keys()
    for _, k in ipairs(PICKER_KEYS) do mp.remove_key_binding(k) end
end

function P.close()
    if not cur then return end
    if host.user_opts.track_menu_animation then
        fading = { m = cur, t0 = mp.get_time() }
    else
        fading = nil
    end
    cur = nil
    unbind_keys()
    host.request_tick()
end

local function submit_current()
    local m = cur
    if not m then return end
    if m.input_mode then
        local txt = trim(m.input_text or "")
        if txt == "" and #(m.items or {}) == 0 then
            host.request_tick()
            return
        end
        local cb = m.on_input_submit
        m.input_mode = false
        if cb then cb(txt) end
        host.request_tick()
        return
    end
    local it = m.filtered and m.filtered[m.selected]
    if not it or not it.run then return end
    local keep = it.keep_open == true
    if not keep then P.close() end
    it.run(it)
    if keep and cur then
        if it.refresh then it.refresh(it) end
        mp.add_timeout(0.06, function()
            if cur and cur == m and it.refresh then
                it.refresh(it)
                host.request_tick()
            end
        end)
        host.request_tick()
    end
end

local function move_sel(delta)
    local m = cur
    if not m or not m.filtered or #m.filtered == 0 then return end
    m.kb_nav = true
    m.selected = ((m.selected - 1 + delta) % #m.filtered) + 1
    local max_vis = m.max_vis or 10
    if m.selected <= m.scroll then m.scroll = m.selected - 1
    elseif m.selected > m.scroll + max_vis then m.scroll = m.selected - max_vis end
    host.request_tick()
end

local function scroll_list(delta)
    local m = cur
    if not m or not m.filtered or #m.filtered == 0 then return end
    local max_vis = m.max_vis or 10
    local max_s = math.max(0, #m.filtered - max_vis)
    m.scroll = math.max(0, math.min(max_s, (m.scroll or 0) + delta))
    if m.selected <= m.scroll then
        m.selected = m.scroll + 1
    elseif m.selected > m.scroll + max_vis then
        m.selected = math.min(#m.filtered, m.scroll + max_vis)
    end
    host.request_tick()
end

local function bind_keys()
    unbind_keys()
    mp.add_forced_key_binding("ESC", "mx-pk-esc", function()
        if cur and cur.input_mode and #(cur.items or {}) > 0 then
            cur.input_mode = false
            host.request_tick()
        else
            P.close()
        end
    end)
    mp.add_forced_key_binding("UP", "mx-pk-up", function() move_sel(-1) end, { repeatable = true })
    mp.add_forced_key_binding("DOWN", "mx-pk-down", function() move_sel(1) end, { repeatable = true })
    mp.add_forced_key_binding("PGUP", "mx-pk-pgup", function() move_sel(-6) end, { repeatable = true })
    mp.add_forced_key_binding("PGDWN", "mx-pk-pgdn", function() move_sel(6) end, { repeatable = true })
    mp.add_forced_key_binding("HOME", "mx-pk-home", function()
        if not cur or not cur.filtered or #cur.filtered == 0 then return end
        cur.kb_nav = true
        cur.selected, cur.scroll = 1, 0
        host.request_tick()
    end)
    mp.add_forced_key_binding("END", "mx-pk-end", function()
        if not cur or not cur.filtered or #cur.filtered == 0 then return end
        local max_vis = cur.max_vis or 10
        cur.kb_nav = true
        cur.selected = #cur.filtered
        cur.scroll = math.max(0, #cur.filtered - max_vis)
        host.request_tick()
    end)
    mp.add_forced_key_binding("WHEEL_UP", "mx-pk-wheelup", function() scroll_list(-2) end, { repeatable = true })
    mp.add_forced_key_binding("WHEEL_DOWN", "mx-pk-wheeldown", function() scroll_list(2) end, { repeatable = true })
    mp.add_forced_key_binding("ENTER", "mx-pk-enter", submit_current)
    mp.add_forced_key_binding("KP_ENTER", "mx-pk-kpenter", submit_current)
    mp.add_forced_key_binding("BS", "mx-pk-bs", function()
        if not cur then return end
        if cur.input_mode then
            cur.input_text = utf8_pop(cur.input_text or "")
        else
            cur.filter = utf8_pop(cur.filter or "")
            cur.selected, cur.scroll = 1, 0
        end
        host.request_tick()
    end, { repeatable = true })
    mp.add_forced_key_binding("Ctrl+u", "mx-pk-ctrlu", function()
        if not cur then return end
        if cur.input_mode then cur.input_text = "" else cur.filter = ""; cur.selected, cur.scroll = 1, 0 end
        host.request_tick()
    end)
    -- Explicitly intercept SPACE so complex hold-speed binding never steals spaces while typing in picker
    mp.add_forced_key_binding("SPACE", "mx-pk-space", function(ev)
        if not cur or not ev then return end
        if ev.event ~= "down" and ev.event ~= "repeat" and ev.event ~= "press" then return end
        if cur.input_mode then
            cur.input_text = (cur.input_text or "") .. " "
        else
            cur.filter = (cur.filter or "") .. " "
            cur.selected, cur.scroll = 1, 0
        end
        host.request_tick()
    end, { complex = true, repeatable = true })
    mp.add_forced_key_binding("ANY_UNICODE", "mx-pk-any", function(ev)
        if not cur or not ev then return end
        if ev.event ~= "down" and ev.event ~= "repeat" and ev.event ~= "press" then return end
        local ch = ev.key_text
        if not ch or ch == "" or ch:byte(1) < 32 then return end
        if cur.input_mode then
            cur.input_text = (cur.input_text or "") .. ch
        else
            cur.filter = (cur.filter or "") .. ch
            cur.selected, cur.scroll = 1, 0
        end
        host.request_tick()
    end, { complex = true, repeatable = true })
end

function P.open(cfg)
    host.close_menus()
    cfg.items = cfg.items or {}
    cfg.filter = cfg.filter or ""
    cfg.selected = cfg.selected or 1
    cfg.scroll = cfg.scroll or 0
    cfg.born = mp.get_time()
    cfg.hits = {}
    local mx, my = host.get_virt_mouse_pos()
    cfg.last_mx, cfg.last_my = mx, my
    cfg.kb_nav = true
    cur = cfg
    fading = nil
    bind_keys()
    host.request_tick()
end

-- =============================================================================
-- Geometry & Frosted Obsidian Glass Rendering
-- =============================================================================
local function compute_geometry(m)
    local pw = host.osc_param.playresx or 1280
    local ph = host.osc_param.playresy or 720
    local fs = math.max(15, tonumber(host.user_opts.track_menu_font_size) or 17)
    local has_lang = (m.mode == "sub_search")
    local row_h = math.floor(fs * 2.1 + 0.5)
    local header_h = 52
    local search_h = 40
    local lang_h = has_lang and 36 or 0
    local footer_h = 30
    local pad_x = 18

    local chrome_h = header_h + search_h + lang_h + 16 + footer_h
    local avail_rows = math.max(1, math.floor((ph - 60 - chrome_h) / row_h))
    local max_vis = math.min(has_lang and 8 or 10, avail_rows)
    m.max_vis = max_vis
    filter_items(m)

    local vis_n = math.max(1, math.min(max_vis, #m.filtered))
    local w = math.min(660, math.max(380, pw - 56))
    local h = math.min(ph - 40, chrome_h + vis_n * row_h)
    local x0 = math.floor((pw - w) / 2 + 0.5)
    local y0 = math.floor((ph - h) / 2 + 0.5)

    return {
        pw = pw, ph = ph, fs = fs, pad_x = pad_x,
        x0 = x0, y0 = y0, x1 = x0 + w, y1 = y0 + h,
        w = w, h = h, row_h = row_h, vis_n = vis_n,
        header_h = header_h, search_h = search_h, lang_h = lang_h, footer_h = footer_h,
        has_lang = has_lang, max_vis = max_vis,
    }
end

local function in_box(mx, my, b)
    return mx >= b.x0 and mx <= b.x1 and my >= b.y0 and my <= b.y1
end

local function render_one(ass, m, fade, dy, interactive)
    local g = compute_geometry(m)
    local p = menu_ext.palette()
    local mx, my = -9999, -9999
    local mouse_moved = false
    if interactive then
        mx, my = host.get_virt_mouse_pos()
        if mx >= 0 and my >= 0 and (mx ~= m.last_mx or my ~= m.last_my) then
            mouse_moved = true
            m.kb_nav = false
        end
        m.last_mx, m.last_my = mx, my
    end
    local hits = {}
    if interactive then m.hits = hits; m.geom = g end

    local rad = math.max(10, (tonumber(host.user_opts.track_menu_radius) or 8) + 3)
    local row_r = math.max(6, tonumber(host.user_opts.track_menu_radius) or 6)

    -- Gentle cinema backdrop dim
    draw_rect(ass, 0, 0, g.pw, g.ph, 0, "000000", 0.38 * fade)

    -- Elevated obsidian glass card (ambient shadow + hairline border + specular top sheen)
    menu_ext.draw_glass_card(ass, g.x0, g.y0 + dy, g.x1, g.y1 + dy, rad, fade, p)

    local px0, px1 = g.x0 + g.pad_x, g.x1 - g.pad_x
    local y = g.y0 + dy + 16

    -- Header title
    draw_text(ass, px0, y + 6, 4, host.fit_text(m.title or "Select", px1 - px0 - 160, g.fs + 1), g.fs + 1, p.fg, 0.98 * fade, true)

    -- Close button
    local cx0, cx1, cy0, cy1 = px1 - 24, px1, y - 4, y + 20
    local chov = interactive and in_box(mx, my, { x0 = cx0, y0 = cy0, x1 = cx1, y1 = cy1 })
    draw_rect(ass, cx0, cy0, cx1, cy1, 6, chov and p.hov or p.surf, 0.88 * fade)
    draw_text(ass, (cx0 + cx1) / 2, (cy0 + cy1) / 2, 5, "×", 17, chov and p.fg or p.fg_dim, 0.95 * fade, false)
    hits[#hits + 1] = { x0 = cx0, y0 = cy0, x1 = cx1, y1 = cy1, click = P.close }

    -- Subtitle / Editable Title Pill (for Online Subtitles!)
    if m.mode == "sub_search" then
        local qlabel = (m.sub_query and m.sub_query ~= "") and (m.sub_query .. "  ✎") or "Edit Title  ✎"
        local qw = math.min(220, math.floor(host.text_width(qlabel, 12) + 18))
        local qx1 = cx0 - 8
        local qx0 = qx1 - qw
        local qhov = interactive and in_box(mx, my, { x0 = qx0, y0 = cy0, x1 = qx1, y1 = cy1 })
        draw_rect(ass, qx0 - 0.8, cy0 - 0.8, qx1 + 0.8, cy1 + 0.8, 12.8, qhov and p.acc or p.bd, 0.72 * fade)
        draw_rect(ass, qx0, cy0, qx1, cy1, 12, qhov and p.hov or p.surf, 0.92 * fade)
        draw_text(ass, (qx0 + qx1) / 2, (cy0 + cy1) / 2, 5, host.fit_text(qlabel, qw - 12, 12), 12,
            qhov and p.acc or p.fg_dim, 0.96 * fade, qhov)
        hits[#hits + 1] = {
            x0 = qx0, y0 = cy0, x1 = qx1, y1 = cy1,
            click = function()
                m.input_mode = true
                m.input_prompt = "Movie / Show Title: "
                m.input_text = m.sub_query or ""
                m.on_input_submit = function(q)
                    if q ~= "" then
                        P.close()
                        mp.commandv("script-message-to", "qol", "sub-search-run", m.sub_lang or "", q)
                    end
                end
                host.request_tick()
            end,
        }
    end
    if m.subtitle and m.subtitle ~= "" then
        draw_text(ass, px0, y + 24, 4, host.fit_text(m.subtitle, px1 - px0 - 36, 12), 12, p.fg_muted, 0.92 * fade, false)
    end

    y = g.y0 + dy + g.header_h

    -- Search / Filter bar with vector magnifying glass + live match count
    local sb_h = 32
    local is_inp = m.input_mode == true
    local has_f = (m.filter and m.filter ~= "")
    draw_rect(ass, px0 - 1, y - 1, px1 + 1, y + sb_h + 1, 8, (is_inp or has_f) and p.acc or p.bd, 0.78 * fade)
    draw_rect(ass, px0, y, px1, y + sb_h, 7, p.keycap, 0.95 * fade)

    draw_search_icon(ass, px0 + 16, y + sb_h / 2, (is_inp or has_f) and p.acc or p.fg_muted, fade)

    if is_inp then
        local txt = (m.input_prompt or "Search: ") .. (m.input_text or "") .. "▏"
        draw_text(ass, px0 + 32, y + sb_h / 2, 4, host.fit_text(txt, px1 - px0 - 94, 14), 14, p.fg, 0.98 * fade, false)
        draw_text(ass, px1 - 10, y + sb_h / 2, 6, "Enter ↵", 11, p.acc, 0.96 * fade, true)
    else
        local count_txt = has_f and string.format("%d / %d", #m.filtered, #m.items) or (tostring(#m.items))
        local count_w = math.floor(host.text_width(count_txt, 11) + 14)
        draw_text(ass, px1 - 10, y + sb_h / 2, 6, count_txt, 11, p.fg_muted, 0.85 * fade, false)
        local ph_txt = m.mode == "sub_search"
            and "Filter results..."
            or "Type to filter..."
        draw_text(ass, px0 + 32, y + sb_h / 2, 4,
            host.fit_text(has_f and (m.filter .. "▏") or ph_txt, px1 - px0 - 44 - count_w, 13),
            13, has_f and p.fg or p.fg_muted, 0.95 * fade, false)
    end
    y = y + g.search_h

    -- Quick language chips for Online Subtitles
    if g.has_lang then
        local cur_lang = (m.sub_lang or ""):lower()
        local cx = px0
        local ch = 24
        for idx_c, chip in ipairs(SUB_LANG_CHIPS) do
            local cw = math.max(32, math.floor(host.text_width(chip.label, 12) + 15))
            if cx + cw > px1 - 66 then break end
            local active = (chip.code == "" and (cur_lang == "" or cur_lang == "auto"))
                or (chip.code ~= "" and cur_lang:find(chip.code, 1, true) ~= nil)
            local box = { x0 = cx, y0 = y, x1 = cx + cw, y1 = y + ch }
            local hov = interactive and in_box(mx, my, box)
            draw_rect(ass, box.x0, box.y0, box.x1, box.y1, ch / 2,
                active and p.acc or (hov and p.hov or p.surf),
                (active and 0.96 or 0.90) * fade)
            draw_text(ass, cx + cw / 2, y + ch / 2, 5, chip.label, 12,
                active and p.on_acc or (hov and p.fg or p.fg_dim),
                0.98 * fade, active)
            local code = chip.code
            hits[#hits + 1] = {
                x0 = box.x0, y0 = box.y0, x1 = box.x1, y1 = box.y1,
                click = function()
                    P.close()
                    mp.commandv("script-message-to", "qol", "sub-search-run", code == "" and "__DEFAULT__" or code, m.sub_query or "")
                end,
            }
            cx = cx + cw + 5
            -- Subtle vertical separator after Auto
            if idx_c == 1 then
                draw_rect(ass, cx + 1, y + 5, cx + 2, y + ch - 5, 0, "FFFFFF", 0.14 * fade)
                cx = cx + 7
            end
        end
        local ow = math.min(66, px1 - cx)
        if ow >= 48 then
            local box = { x0 = cx, y0 = y, x1 = cx + ow, y1 = y + ch }
            local hov = interactive and in_box(mx, my, box)
            draw_rect(ass, box.x0, box.y0, box.x1, box.y1, ch / 2, hov and p.hov or p.surf, 0.90 * fade)
            draw_text(ass, cx + ow / 2, y + ch / 2, 5, "Other…", 12, hov and p.fg or p.fg_dim, 0.95 * fade, false)
            hits[#hits + 1] = {
                x0 = box.x0, y0 = box.y0, x1 = box.x1, y1 = box.y1,
                click = function()
                    m.input_mode = true
                    m.input_prompt = "Language (e.g. ita, rus, fra): "
                    m.input_text = ""
                    m.on_input_submit = function(lang)
                        P.close()
                        mp.commandv("script-message-to", "qol", "sub-search-run", lang == "" and "__DEFAULT__" or lang, m.sub_query or "")
                    end
                    host.request_tick()
                end,
            }
        end
        y = y + g.lang_h
    end

    -- Subtle divider between controls & rows
    draw_rect(ass, px0, y - 3, px1, y - 2, 0, "FFFFFF", 0.08 * fade)

    -- List rows
    local list_y0 = y + 2
    local list_y1 = list_y0 + g.vis_n * g.row_h
    if #m.filtered == 0 then
        local empty_msg = "No matching items"
        if trim(m.filter or "") == "" and #(m.items or {}) == 0 then
            if m.empty_text and m.empty_text ~= "" then
                empty_msg = m.empty_text
            elseif m.mode == "history" then
                empty_msg = "No watch history yet — play any file to build history"
            elseif m.mode == "playlist" then
                empty_msg = "Playlist is empty — drag & drop files or press Ctrl+O"
            elseif m.mode == "chapters" then
                empty_msg = "This video has no chapters"
            elseif m.mode == "bookmarks" then
                empty_msg = "No bookmarks saved for this video — press 'b' to save one"
            elseif m.mode == "sub_search" then
                empty_msg = "No subtitle matches — enter a title above and press Enter"
            end
        end
        draw_text(ass, (px0 + px1) / 2, list_y0 + g.row_h / 2, 5,
            host.fit_text(empty_msg, px1 - px0 - 20, 14), 14, p.fg_muted, 0.90 * fade, false)
    else
        local scroll = m.scroll or 0
        local has_sb = #m.filtered > g.max_vis
        local rx1 = has_sb and (px1 - 11) or px1

        -- Pre-pass hover update before drawing rows so moving cursor down never flashes two selected rows
        if mouse_moved then
            for slot = 1, g.vis_n do
                local idx = scroll + slot
                if not m.filtered[idx] then break end
                local ry0 = list_y0 + (slot - 1) * g.row_h
                if in_box(mx, my, { x0 = px0 - 3, y0 = ry0, x1 = rx1 + 3, y1 = ry0 + g.row_h }) then
                    m.selected = idx
                    break
                end
            end
        end

        for slot = 1, g.vis_n do
            local idx = scroll + slot
            local it = m.filtered[idx]
            if not it then break end
            local ry0 = list_y0 + (slot - 1) * g.row_h
            local ry1 = ry0 + g.row_h
            local rbox = { x0 = px0 - 3, y0 = ry0, x1 = rx1 + 3, y1 = ry1 }
            local hov = interactive and in_box(mx, my, rbox)
            local sel = interactive and (m.selected == idx)

            if sel or (hov and not m.kb_nav) then
                menu_ext.draw_row_highlight(ass, px0 - 3, ry0, rx1 + 3, ry1, row_r, sel, fade, p)
            end

            local cy = (ry0 + ry1) / 2
            local tx = px0 + 12
            if it.active then
                draw_text(ass, tx, cy, 4, "●", g.fs - 4, p.acc, 0.98 * fade, false)
                tx = tx + 15
            end

            local right_edge = rx1 - 10

            -- Optional per-row delete button (Bookmarks)
            if it.on_delete then
                local dx0, dx1, dy0, dy1 = rx1 - 26, rx1 - 4, ry0 + 6, ry1 - 6
                local dhov = interactive and in_box(mx, my, { x0 = dx0, y0 = dy0, x1 = dx1, y1 = dy1 })
                draw_rect(ass, dx0, dy0, dx1, dy1, 5, dhov and p.err or p.surf, (dhov and 0.90 or 0.60) * fade)
                draw_text(ass, (dx0 + dx1) / 2, cy, 5, "×", 14, dhov and "FFFFFF" or p.fg_dim, 0.96 * fade, false)
                local del = it.on_delete
                hits[#hits + 1] = { x0 = dx0, y0 = dy0, x1 = dx1, y1 = dy1, click = function() del(); host.request_tick() end }
                right_edge = dx0 - 8
            end

            -- Optional tactile capsule switch (Command Palette toggles)
            if it.toggle_state ~= nil then
                local sw = menu_ext.draw_switch(ass, right_edge, cy, it.toggle_state == true, fade, false, p)
                right_edge = right_edge - sw - 10
            -- Optional recessed keycap (Command Palette / Shortcuts)
            elseif it.keycap and it.keycap ~= "" then
                local kw = menu_ext.draw_keycap(ass, right_edge, cy, it.keycap, fade, p)
                right_edge = right_edge - kw - 10
            -- Optional progress bar + timestamp (Recently Watched)
            elseif it.progress ~= nil then
                if it.badge and it.badge ~= "" then
                    local tw = math.floor(host.text_width(it.badge, 11))
                    draw_text(ass, right_edge, cy, 6, it.badge, 11, p.fg_muted, 0.94 * fade, false)
                    right_edge = right_edge - tw - 10
                end
                local pw_bar = 48
                local bx1 = right_edge
                local bx0 = bx1 - pw_bar
                draw_rect(ass, bx0, cy - 2, bx1, cy + 2, 2, p.surf, 0.90 * fade)
                local fill_w = math.max(4, pw_bar * math.max(0.02, math.min(1, it.progress)))
                draw_rect(ass, bx0, cy - 2, bx0 + fill_w, cy + 2, 2, p.acc, 0.92 * fade)
                right_edge = bx0 - 12
            -- Optional status badge pill
            elseif it.badge and it.badge ~= "" then
                local bfs = 11
                local bw = math.min(176, math.floor(host.text_width(it.badge, bfs) + 14))
                local bx0, bx1 = right_edge - bw, right_edge
                local bh = 19
                local bcol = it.badge_ok and p.ok or (it.badge_accent and p.acc or p.fg_dim)
                local active_b = it.badge_ok or it.badge_accent
                draw_rect(ass, bx0, cy - bh / 2, bx1, cy + bh / 2, bh / 2,
                    active_b and bcol or p.surf, (active_b and 0.18 or 0.80) * fade)
                draw_text(ass, (bx0 + bx1) / 2, cy, 5, host.fit_text(it.badge, bw - 8, bfs), bfs,
                    bcol, 0.98 * fade, active_b)
                right_edge = bx0 - 10
            end

            -- Optional muted category tag (Command Palette)
            if it.category and it.category ~= "" then
                local cw = math.floor(host.text_width(it.category, 11))
                draw_text(ass, right_edge, cy, 6, it.category, 11, p.fg_muted, 0.72 * fade, false)
                right_edge = right_edge - cw - 12
            end

            draw_text(ass, tx, cy, 4,
                host.fit_text(it.label or "", math.max(40, right_edge - tx), g.fs - 1),
                g.fs - 1, (sel or it.active) and p.fg or p.fg_dim, 0.98 * fade, sel or it.active)

            local pick_idx = idx
            local hit_x1 = it.on_delete and (rx1 - 28) or (rx1 + 3)
            hits[#hits + 1] = {
                x0 = px0 - 3, y0 = ry0, x1 = hit_x1, y1 = ry1,
                click = function()
                    m.selected = pick_idx
                    submit_current()
                end,
            }
        end

        if has_sb then
            local sb_top, sb_bot = list_y0 + 3, list_y1 - 3
            menu_ext.draw_scrollbar(ass, px1 - 1, sb_top, sb_bot, g.vis_n, #m.filtered, scroll, fade, p)
            hits[#hits + 1] = {
                x0 = px1 - 10, y0 = sb_top, x1 = px1 + 4, y1 = sb_bot,
                click = function()
                    local _, cy_click = host.get_virt_mouse_pos()
                    local frac = math.max(0, math.min(1, (cy_click - sb_top) / math.max(1, sb_bot - sb_top)))
                    local max_s = math.max(0, #m.filtered - g.vis_n)
                    m.scroll = math.floor(frac * max_s + 0.5)
                    if m.selected <= m.scroll then m.selected = m.scroll + 1
                    elseif m.selected > m.scroll + g.vis_n then m.selected = math.min(#m.filtered, m.scroll + g.vis_n) end
                    host.request_tick()
                end,
            }
        end
    end

    -- Subtle footer
    local footer = is_inp
        and "Type title  ·  Enter to search  ·  Esc cancel"
        or (m.footer or "↑/↓ Navigate   ·   Type to filter   ·   Enter Select   ·   Esc Close")
    draw_text(ass, (px0 + px1) / 2, g.y1 + dy - 14, 5, footer, 11, p.fg_muted, 0.82 * fade, false)
end

function P.render(ass)
    local now = mp.get_time()
    local anim = host.user_opts.track_menu_animation
    local dist = math.max(0, tonumber(host.user_opts.track_menu_animation_distance) or 12)
    if fading then
        local age = now - fading.t0
        if not anim or age >= 0.14 then
            fading = nil
        else
            local k = age / 0.14
            render_one(ass, fading.m, 1 - k, k * k * dist, false)
            host.request_tick()
        end
    end
    if not cur then return end
    local fade, dy = 1, 0
    if anim then
        local age = math.max(0, now - (cur.born or now))
        if age < 0.14 then
            local k = age / 0.14
            fade = k
            dy = ((1 - k) * (1 - k) * (1 - k)) * dist
            host.request_tick()
        end
    end
    render_one(ass, cur, fade, dy, true)
end

function P.handle_event(source, what)
    local m = cur
    if not m then return false end
    if source == "mouse_move" then
        host.request_tick()
        return true
    end
    if source == "wheel_up" or source == "wheel_down" then
        scroll_list((source == "wheel_down") and 2 or -2)
        return true
    end
    if source == "mbtn_right" then
        -- Swallow down and dismiss on up so the release never leaks to OSC underneath
        if what == "up" then P.close() end
        return true
    end
    if source == "mbtn_left" or source == "shift+mbtn_left" then
        if what == "down" then
            local mx, my = host.get_virt_mouse_pos()
            local hits = m.hits or {}
            for i = #hits, 1, -1 do
                if in_box(mx, my, hits[i]) then
                    hits[i].click()
                    return true
                end
            end
            local g = m.geom
            if g and not in_box(mx, my, g) then P.close() end
            return true
        end
        return true
    end
    return false
end

-- =============================================================================
-- Built-In Pickers: Watch History, Playlist, Chapters & Ctrl+K Palette
-- =============================================================================
local function read_json(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local raw = f:read("*all"); f:close()
    local d = utils.parse_json(raw or "")
    return type(d) == "table" and d or nil
end

function P.open_history()
    local by_path = {}
    local prog = read_json(mp.command_native({ "expand-path", "~~/progress_history.json" }))
    if type(prog) == "table" then
        for p, info in pairs(prog) do
            if type(info) == "table" and type(p) == "string" and p ~= "" then
                local is_url = p:match("^https?://") ~= nil
                if is_url or utils.file_info(p) then
                    by_path[p] = {
                        path = p, title = info.title or p:match("([^\\/]+)$") or p,
                        pos = tonumber(info.pos) or 0, dur = tonumber(info.dur) or 0,
                        ts = tonumber(info.ts) or 0, is_url = is_url,
                    }
                end
            end
        end
    end
    local wh_path = mp.command_native({ "expand-path", mp.get_property("watch-history-path") or "~~state/watch_history.jsonl" })
    local f = io.open(wh_path, "rb")
    if f then
        for line in f:lines() do
            local e = utils.parse_json(line)
            if type(e) == "table" and type(e.path) == "string" and e.path ~= "" then
                local is_url = e.path:match("^https?://") ~= nil
                if is_url or utils.file_info(e.path) then
                    local ex = by_path[e.path]
                    local ts = tonumber(e.time) or 0
                    if not ex then
                        by_path[e.path] = {
                            path = e.path,
                            title = (e.title and e.title ~= "") and e.title or (e.path:match("([^\\/]+)$") or e.path),
                            pos = 0, dur = 0, ts = ts, is_url = is_url,
                        }
                    elseif ts > ex.ts then ex.ts = ts end
                end
            end
        end
        f:close()
    end
    local list = {}
    for _, v in pairs(by_path) do list[#list + 1] = v end
    table.sort(list, function(a, b) return (a.ts or 0) > (b.ts or 0) end)

    local items = {}
    for i = 1, math.min(30, #list) do
        local r = list[i]
        local has_prog = (r.dur > 0 and r.pos > 0)
        local path = r.path
        items[#items + 1] = {
            label = r.title,
            progress = has_prog and (r.pos / r.dur) or nil,
            badge = has_prog and (fmt_time(r.pos) .. " / " .. fmt_time(r.dur)) or (r.is_url and "Stream" or nil),
            run = function() mp.commandv("loadfile", path, "replace") end,
        }
    end
    P.open({
        mode = "history",
        title = "Recently Watched",
        subtitle = #items > 0 and "Resume any recent movie, episode, or stream" or "No watch history yet",
        items = items,
    })
end

function P.open_playlist()
    local pl = mp.get_property_native("playlist") or {}
    local items = {}
    for i, e in ipairs(pl) do
        local name = (e.title and e.title ~= "") and e.title or (e.filename and e.filename:match("([^\\/]+)$")) or ("Item " .. i)
        local idx0 = i - 1
        items[#items + 1] = {
            label = string.format("%02d.  %s", i, name),
            active = e.current == true,
            badge = e.current and "Playing" or nil,
            badge_accent = e.current == true,
            run = function() mp.set_property_number("playlist-pos", idx0) end,
        }
    end
    P.open({ mode = "playlist", title = "Playlist", subtitle = tostring(#items) .. " items in queue", items = items })
end

function P.open_chapters()
    local chs = mp.get_property_native("chapter-list") or {}
    local cur_ch = mp.get_property_number("chapter", -1) or -1
    local items = {}
    for i, ch in ipairs(chs) do
        local title = ch.title or ("Chapter " .. i)
        if not title:find("%[SponsorBlock%]") then
            local idx0 = i - 1
            items[#items + 1] = {
                label = title,
                badge = fmt_time(ch.time or 0),
                active = (cur_ch == idx0),
                run = function() mp.set_property_number("chapter", idx0) end,
            }
        end
    end
    P.open({ mode = "chapters", title = "Chapters", subtitle = tostring(#items) .. " chapters", items = items })
end

function P.open_palette()
    local function toggle_item(label, cat, prop, cmd, kw)
        local function read()
            if prop == "loop-file" then
                local lf = tostring(mp.get_property("loop-file", "no") or "no")
                return lf ~= "no" and lf ~= "0" and lf ~= "" and lf ~= "false"
            end
            return mp.get_property_bool(prop, false)
        end
        return {
            label = label,
            category = cat,
            keywords = kw,
            toggle_state = read(),
            keep_open = true,
            run = function() menu_ext.run_silent_cmd(cmd) end,
            refresh = function(self) self.toggle_state = read() end,
        }
    end

    local open_file_cmd = is_windows and "script-message-to dialog open" or "script-binding qol/open-file"
    local clip_cmd = is_windows and "script-message-to dialog open-clipboard" or "script-binding qol/open-clipboard"
    local sub_load_cmd = is_windows and "script-message-to dialog open add-sub" or "script-binding qol/load-sub"

    local smode = mp.get_property_native("user-data/qol/shader-mode") or "off"
    local apreset = mp.get_property_native("user-data/qol/audio-preset") or "default"
    local sleep_lbl = mp.get_property_native("user-data/qol/sleep-timer") or ""

    local items = {
        { label = "Search Dialogue / Jump to Quote...", category = "Subtitles", keycap = "Ctrl+F", keywords = "dialogue quote subtitle search find lines", run = function() mp.commandv("script-message-to", "qol", "sub-dialogue-search") end },
        { label = "Search Subtitles Online...", category = "Subtitles", keycap = "Ctrl+Shift+S", keywords = "subs download opensubtitles", run = function() mp.commandv("script-binding", "qol/sub-search") end },
        { label = "Load External Subtitle File...", category = "Subtitles", keycap = "Ctrl+Shift+O", keywords = "subs srt ass", run = function() mp.command(sub_load_cmd) end },
        toggle_item("Show Subtitles", "Subtitles", "sub-visibility", "cycle sub-visibility", "subs hide toggle"),
        toggle_item("Auto-Find Missing Subtitles", "Subtitles", "user-data/qol/auto-find-subs", "script-binding qol/toggle-auto-sub", "subs auto online"),
        { label = "Auto-Sync Subtitle to Audio (ffsubsync)", category = "Subtitles", keywords = "ffsubsync alass align", run = function() mp.commandv("script-binding", "qol/sub-auto-sync") end },
        { label = "Reset Subtitle Sync (0.0s)", category = "Subtitles", keycap = "Shift+Z", keywords = "delay reset", run = function() mp.commandv("script-binding", "qol/sub-delay-reset") end },

        { label = "Anime4K: Off (Default / Movies)", category = "Video", keycap = "Ctrl+0", active = smode == "off", run = function() mp.commandv("script-binding", "qol/shader-off") end },
        { label = "Anime4K: Mode A — Crisp (Anime)", category = "Video", keycap = "Ctrl+1", active = smode == "crisp", run = function() mp.commandv("script-binding", "qol/shader-crisp") end },
        { label = "Anime4K: Mode B — Soft (Anime)", category = "Video", keycap = "Ctrl+2", active = smode == "soft", run = function() mp.commandv("script-binding", "qol/shader-soft") end },
        toggle_item("Auto-Detect Anime Shaders", "Video", "user-data/qol/auto-shader", "script-binding qol/toggle-auto-shader", "anime4k auto detect shader"),
        toggle_item("Autocrop Black Bars", "Video", "user-data/qol/autocrop-active", "script-message-to qol toggle-autocrop", "crop black bars letterbox ultrawide"),
        toggle_item("Debanding (Fix Color Banding)", "Video", "deband", "script-binding qol/deband", "video filter"),
        { label = "Stream Quality Switcher", category = "Video", keycap = "Alt+Q", keywords = "youtube resolution 4k 1080p", run = function() mp.commandv("script-binding", "qol/stream-quality") end },
        { label = "Reset Picture Settings", category = "Video", keywords = "brightness contrast saturation gamma", run = function() mp.commandv("script-binding", "qol/pic-reset") end },

        { label = "Audio Preset: Default (Flat)", category = "Audio", active = apreset == "default", run = function() mp.commandv("script-binding", "qol/audio-default") end },
        { label = "Audio Preset: Cinema 5.1→2.0 Downmix", category = "Audio", active = apreset == "downmix", keywords = "surround 5.1 stereo downmix", run = function() mp.commandv("script-binding", "qol/audio-downmix") end },
        { label = "Audio Preset: Headphone Spatial", category = "Audio", active = apreset == "headphone", keywords = "crossfeed headphones spatial", run = function() mp.commandv("script-binding", "qol/audio-headphone") end },
        { label = "Audio Preset: Night Mode", category = "Audio", active = apreset == "night", keywords = "compress quiet late night", run = function() mp.commandv("script-binding", "qol/audio-night") end },
        { label = "Audio Preset: Dialogue Boost", category = "Audio", active = apreset == "dialogue", keywords = "voice speech clear", run = function() mp.commandv("script-binding", "qol/audio-dialogue") end },

        { label = "Open Media File...", category = "Open", keycap = "Ctrl+O", run = function() mp.command(open_file_cmd) end },
        { label = "Open URL / Clipboard", category = "Open", keycap = "Ctrl+V", run = function() mp.command(clip_cmd) end },
        { label = "Browse Folders...", category = "Open", keycap = "Shift+P", run = function() mp.commandv("script-binding", "qol/browse-folder") end },
        { label = "Recently Watched", category = "Open", keycap = "h", run = P.open_history },
        { label = "Playlist", category = "Open", run = P.open_playlist },
        { label = "Chapters", category = "Open", run = P.open_chapters },

        { label = "Sleep Timer...", category = "Playback", badge = (sleep_lbl ~= "" and sleep_lbl or nil), badge_accent = (sleep_lbl ~= ""), keywords = "sleep timer pause fade countdown", run = function() mp.commandv("script-message-to", "qol", "sleep-timer-menu") end },
        { label = "Save Scene Bookmark", category = "Playback", keycap = "b", run = function() mp.commandv("script-binding", "qol/bookmark-add") end },
        { label = "Jump to Bookmark...", category = "Playback", keycap = "Shift+B", run = function() mp.commandv("script-binding", "qol/bookmark-list") end },
        { label = "Skip Intro / OP (+85s fallback)", category = "Playback", keycap = "k", run = function() mp.commandv("script-binding", "qol/skip-op") end },
        toggle_item("Loop Current File", "Playback", "loop-file", "cycle-values loop-file inf no", "repeat"),
        toggle_item("Auto-Skip OP/ED Chapters", "Playback", "user-data/qol/auto-skip-oped", "script-binding qol/toggle-auto-skip-oped", "anime intro outro"),
        toggle_item("Auto-Pause on Minimize", "Playback", "user-data/qol/auto-pause-minimize", "script-binding qol/toggle-auto-pause", "window"),
        toggle_item("YouTube SponsorBlock", "Playback", "user-data/qol/sponsorblock", "script-binding qol/toggle-sponsorblock", "ads skip"),
        toggle_item("Discord Rich Presence", "System", "user-data/qol/discord-rpc", "script-binding qol/toggle-discord-rpc", "status"),

        { label = "Take Screenshot (With Subtitles)", category = "Capture", keycap = "s", run = function() mp.add_timeout(0.10, function() mp.commandv("script-binding", "qol/screenshot") end) end },
        { label = "Take Screenshot (No Subtitles)", category = "Capture", keycap = "Shift+S", run = function() mp.add_timeout(0.10, function() mp.commandv("script-binding", "qol/screenshot-video") end) end },
        toggle_item("Burn Subtitles in Clips", "Capture", "user-data/qol/clip-burn-subs", "script-binding qol/toggle-clip-burn-subs", "ffmpeg mp4 gif"),
        { label = "Export MP4 Clip (from A-B Loop)", category = "Capture", keywords = "ffmpeg", run = function() mp.commandv("script-binding", "qol/export-mp4") end },
        { label = "Export GIF (from A-B Loop, <=20s)", category = "Capture", keywords = "ffmpeg", run = function() mp.commandv("script-binding", "qol/export-gif") end },
        { label = "Keyboard Shortcuts", category = "System", keycap = "F1", run = function() mp.commandv("script-binding", "qol/show-shortcuts") end },
        { label = "Check for Updates", category = "System", run = function() mp.commandv("script-binding", "qol/check-updates") end },
    }
    P.open({
        mode = "palette",
        title = "Command Palette",
        subtitle = "Fuzzy-search actions, switches & tools",
        items = items,
    })
end

function P.open_from_json(payload)
    local d = utils.parse_json(payload or "")
    if type(d) ~= "table" then return end
    local mode = d.mode or "generic"
    local items = {}

    if mode == "sub_search" then
        local vid = d.vid or ""
        local results = d.results or {}
        for _, r in ipairs(results) do
            local idx = r.index
            local is_hash = r.hash_match == true
            local prov = r.provider and tostring(r.provider) or ""
            local item_ref
            item_ref = {
                label = r.label or ("Subtitle #" .. tostring(idx)),
                badge = is_hash and "★ Exact Sync" or (prov ~= "" and prov or nil),
                badge_ok = is_hash,
                keep_open = true,
                run = function(self)
                    for _, other in ipairs(items) do
                        if other._loaded then
                            other.badge = other._orig_badge
                            other.badge_ok = other._orig_ok
                            other.active = false
                            other._loaded = false
                        end
                    end
                    self.badge = "✓ Loaded"
                    self.badge_ok = true
                    self.active = true
                    self._loaded = true
                    mp.commandv("script-message-to", "qol", "sub-download-index", tostring(idx), vid)
                end,
            }
            item_ref._orig_badge = item_ref.badge
            item_ref._orig_ok = item_ref.badge_ok
            items[#items + 1] = item_ref
        end
        P.open({
            mode = "sub_search",
            title = d.title or "Online Subtitles",
            subtitle = (#results > 0)
                and (tostring(#results) .. " matches  ·  Click any result to preview live")
                or "No matches found  ·  Type a different title below",
            sub_query = d.query or "",
            sub_lang = d.lang or "",
            items = items,
            input_mode = (#results == 0),
            input_prompt = "No match — enter movie/show title: ",
            input_text = d.query or "",
            on_input_submit = function(q)
                if q ~= "" then
                    P.close()
                    mp.commandv("script-message-to", "qol", "sub-search-run", d.lang or "", q)
                end
            end,
            footer = "Click match to load live   ·   Click title pill to edit query   ·   Esc Close",
        })
    elseif mode == "quality" then
        for i, opt in ipairs(d.options or {}) do
            local idx = i
            items[#items + 1] = {
                label = opt.label,
                active = opt.current == true,
                badge = opt.current and "Current" or nil,
                badge_accent = opt.current == true,
                run = function() mp.commandv("script-message-to", "qol", "quality-pick", tostring(idx)) end,
            }
        end
        P.open({
            mode = "quality",
            title = "Stream Quality",
            subtitle = "Reloads seamlessly at current timestamp",
            items = items,
        })
    elseif mode == "browse" then
        for _, e in ipairs(d.entries or {}) do
            local kind, path = e.kind, e.path
            items[#items + 1] = {
                label = e.label,
                active = e.current == true,
                badge = e.ext or (kind == "dir" and "Folder" or nil),
                badge_accent = e.current == true,
                run = function() mp.commandv("script-message-to", "qol", "browse-open", kind, path) end,
            }
        end
        P.open({
            mode = "browse",
            title = d.title or "Folder Browser",
            subtitle = d.dir or "",
            items = items,
        })
    elseif mode == "bookmarks" then
        for _, bm in ipairs(d.items or {}) do
            local raw_lbl = tostring(bm.label or "")
            local clean_lbl = raw_lbl:gsub("^%d+:%d%d[:%d]*%s*[—%-]%s*", "")
            if clean_lbl == "" then clean_lbl = raw_lbl end
            local item_ref
            item_ref = {
                label = clean_lbl,
                badge = fmt_time(bm.time or 0),
                bm_time = tonumber(bm.time) or 0,
                run = function() mp.commandv("script-message-to", "qol", "bookmark-jump-time", tostring(item_ref.bm_time)) end,
                on_delete = function()
                    mp.commandv("script-message-to", "qol", "bookmark-delete-time", tostring(item_ref.bm_time))
                    for k, it in ipairs(cur.items) do
                        if it == item_ref then table.remove(cur.items, k); break end
                    end
                    if #cur.items == 0 then P.close() end
                end,
            }
            items[#items + 1] = item_ref
        end
        P.open({
            mode = "bookmarks",
            title = "Scene Bookmarks",
            subtitle = "Click to jump  ·  × to remove",
            items = items,
        })
    elseif mode == "sub_lines" then
        local lines = d.lines or {}
        local cur_t = tonumber(d.cur_time) or 0
        local best_idx = 1
        for i, ln in ipairs(lines) do
            local st = tonumber(ln.t) or 0
            if st <= cur_t + 0.5 then best_idx = i end
        end
        for i, ln in ipairs(lines) do
            local st = tonumber(ln.t) or 0
            local txt = tostring(ln.text or "")
            items[#items + 1] = {
                label = txt,
                badge = fmt_time(st),
                active = (i == best_idx),
                run = function()
                    mp.commandv("script-message-to", "qol", "sub-dialogue-seek", tostring(st))
                end,
            }
        end
        local init_scroll = math.max(0, best_idx - 4)
        P.open({
            mode = "sub_lines",
            title = d.title or "Search Dialogue",
            subtitle = tostring(#items) .. " subtitle lines  ·  Type any quote to jump",
            items = items,
            selected = (#items > 0) and best_idx or 0,
            scroll = init_scroll,
            empty_text = "No dialogue lines found in the active subtitle track",
            footer = "Type to search quotes   ·   Enter / Click Jump   ·   Esc Close",
        })
    elseif mode == "sleep_timer" then
        for _, opt in ipairs(d.options or {}) do
            local key = tostring(opt.key or "")
            items[#items + 1] = {
                label = opt.label or key,
                active = opt.active == true,
                badge = opt.badge,
                badge_accent = opt.active == true,
                run = function()
                    mp.commandv("script-message-to", "qol", "sleep-timer-set", key)
                end,
            }
        end
        P.open({
            mode = "sleep_timer",
            title = "Sleep Timer",
            subtitle = (d.status and d.status ~= "") and ("Active: " .. d.status .. "  ·  Fades volume smoothly before pausing") or "Fades volume smoothly over 5s before pausing",
            items = items,
        })
    elseif mode == "shortcuts" then
        for _, sc in ipairs(d.items or {}) do
            items[#items + 1] = {
                label = sc.desc or sc.label or "",
                keycap = sc.key,
                keep_open = true,
                run = function() end,
            }
        end
        P.open({
            mode = "shortcuts",
            title = "Keyboard Shortcuts",
            subtitle = "Type any action or key to filter",
            footer = "↑/↓ or Scroll to browse   ·   Type to filter   ·   Esc Close",
            items = items,
        })
    end
end

return P
