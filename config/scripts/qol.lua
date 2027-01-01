-- =============================================================================
-- qol.lua — Unified, modular QoL suite for mpv-notty (Windows & Linux)
--   0. Native Linux File Dialogs (kdialog/zenity) & Clipboard (wl-paste/xclip/xsel)
--   1. Auto-Remember External Subtitles (+ delay, debounced & LRU-capped)
--   2. Series / Season Screenshot Organizer
--   3. Undo / Redo Accidental Seek
--   4. Audio Presets (Default / Night Mode / Clear Voice / Bass Boost)
--   5. Anime4K Shaders (with 4K auto-sync), Debanding & Picture Controls
--   6. Smart Anime OP/ED Skip (+85s & optional Auto-Skip OP/ED chapters)
--   7. Auto-Pause on Minimize
--   8. YouTube SponsorBlock (with ModernX seekbar segments)
--   9. Clip & GIF Exporter (FFmpeg, from A-B Loop -> Pictures/mpv Clips/)
--  10. Scene Bookmarks (save & jump to favorite moments)
--  11. On-Demand Update Checker & Safe Updater (mpv + mpv-notty releases)
--  12. Clean On-Screen Movie / Anime Titles
--  13. Folder-Wise Media Browser
--  14. Keyless Online Subtitle Auto-Finder & Interactive Search
--  15. Built-in Keyboard Shortcuts Cheat Sheet (F1)
--  16. YouTube / Web Stream Quality Switcher (Alt+Q)
--  17. Optional Discord Rich Presence (OFF by default, Windows LuaJIT FFI)
-- =============================================================================

local mp = require("mp")
local utils = require("mp.utils")
local mp_input = require("mp.input")

local NOTTY_REPO = "Venkateswara-Sahu/mpv-notty"
local NOTTY_VERSION = "2.1.5"
do
    local vf = io.open(mp.command_native({ "expand-path", "~~/VERSION" }), "rb")
    if vf then
        local txt = (vf:read("*all") or ""):match("^%s*v?(%d+%.%d+%.%d+)")
        vf:close()
        if txt then NOTTY_VERSION = txt end
    end
end

-- =============================================================================
-- Shared Helpers & Persistent Preferences
-- =============================================================================
local is_windows = package.config:sub(1, 1) == "\\"
local path_sep = is_windows and "\\" or "/"
local curl_exe = is_windows and "curl.exe" or "curl"

local function native_path(p)
    if is_windows then
        return (p or ""):gsub("/", "\\")
    end
    return (p or ""):gsub("/+", "/")
end

local function path_key(p)
    if is_windows then
        return (p or ""):lower()
    end
    return p or ""
end

local userprofile = is_windows
    and native_path(os.getenv("USERPROFILE") or os.getenv("HOME") or "")
    or (os.getenv("HOME") or "")
local pictures_dir = native_path(utils.join_path(userprofile, "Pictures"))
local ss_base_dir = native_path(utils.join_path(pictures_dir, "mpv Screenshots"))
local clips_base_dir = native_path(utils.join_path(pictures_dir, "mpv Clips"))
local prefs_path = mp.command_native({ "expand-path", "~~/qol_prefs.json" })

local prefs = {
    auto_skip_oped = false,
    auto_pause_minimize = true,
    sponsorblock = true,
    auto_find_subs = false,
    auto_shader = true,
    clip_burn_subs = false,
    discord_rpc = false,
    discord_client_id = "448016723057049601",
}

local function read_json_file(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local raw = f:read("*all")
    f:close()
    local parsed = utils.parse_json(raw or "")
    return type(parsed) == "table" and parsed or nil
end

local function write_json_file(path, tbl)
    local json = utils.format_json(tbl)
    if not json then return end
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "wb")
    if f then
        local ok_w = f:write(json)
        f:flush()
        f:close()
        if ok_w then
            if os.rename(tmp, path) then return end
            if is_windows then
                os.remove(path)
                if os.rename(tmp, path) then return end
            end
        end
        os.remove(tmp)
    end
    local fb = io.open(path, "wb")
    if not fb then return end
    fb:write(json)
    fb:close()
end

do
    local saved = read_json_file(prefs_path)
    if saved then
        for k, v in pairs(saved) do
            if prefs[k] ~= nil and type(v) == type(prefs[k]) then
                prefs[k] = v
            end
        end
    end
end

local function save_prefs()
    write_json_file(prefs_path, prefs)
end

-- Shared cached playback flags & single time-pos dispatcher (avoids 4x 60 Hz IPC observers)
local qol_is_seeking = false
local qol_is_idle = mp.get_property_bool("idle-active", true)
mp.observe_property("seeking", "bool", function(_, v) qol_is_seeking = (v == true) end)
mp.observe_property("idle-active", "bool", function(_, v) qol_is_idle = (v == true) end)

local time_pos_listeners = {}
local function register_time_pos_listener(fn)
    time_pos_listeners[#time_pos_listeners + 1] = fn
end
mp.observe_property("time-pos", "number", function(_, val)
    if val == nil then return end
    for i = 1, #time_pos_listeners do
        time_pos_listeners[i](val)
    end
end)

local function remove_filter_if_present(prop, label)
    local list = mp.get_property_native(prop)
    if type(list) ~= "table" then return end
    local at_label = "@" .. label
    for i = 1, #list do
        local f = list[i]
        if f and (f.label == label or f.label == at_label) then
            mp.commandv(prop, "remove", at_label)
            return
        end
    end
end

-- Initialize live state properties for menus, popovers & HUDs
mp.set_property("user-data/qol/audio-preset", "default")
mp.set_property("user-data/qol/shader-mode", "off")
mp.set_property("user-data/qol/skip-segments", "")
mp.set_property("user-data/qol/active-skip", "")
mp.set_property("user-data/qol/speed-hold", "")
mp.set_property("user-data/qol/sleep-timer", "")
mp.set_property_bool("user-data/qol/autocrop-active", false)
mp.set_property_bool("user-data/qol/auto-shader", prefs.auto_shader)
mp.set_property_bool("user-data/qol/auto-skip-oped", prefs.auto_skip_oped)
mp.set_property_bool("user-data/qol/auto-pause-minimize", prefs.auto_pause_minimize)
mp.set_property_bool("user-data/qol/sponsorblock", prefs.sponsorblock)
mp.set_property_bool("user-data/qol/auto-find-subs", prefs.auto_find_subs)
mp.set_property_bool("user-data/qol/clip-burn-subs", prefs.clip_burn_subs)
mp.set_property_bool("user-data/qol/discord-rpc", prefs.discord_rpc)

local function utf8_len(s)
    local count, i, n = 0, 1, #s
    while i <= n do
        local c = s:byte(i)
        if c >= 0xF0 then i = i + 4
        elseif c >= 0xE0 then i = i + 3
        elseif c >= 0xC0 then i = i + 2
        else i = i + 1 end
        count = count + 1
    end
    return count
end

local function utf8_sub_chars(s, max_chars)
    local count, i, n = 0, 1, #s
    while i <= n do
        if count >= max_chars then return s:sub(1, i - 1) end
        local c = s:byte(i)
        if c >= 0xF0 then i = i + 4
        elseif c >= 0xE0 then i = i + 3
        elseif c >= 0xC0 then i = i + 2
        else i = i + 1 end
        count = count + 1
    end
    return s
end

local function short_text(text, max_chars)
    max_chars = max_chars or 68
    local s = tostring(text or "")
    if utf8_len(s) <= max_chars then return s end
    return utf8_sub_chars(s, math.max(4, max_chars - 1)) .. "…"
end

-- Smart extension-preserving truncation for filenames in toasts (e.g. long .srt/.ass names)
local function short_filename(name, max_chars)
    max_chars = max_chars or 42
    local s = tostring(name or "")
    if utf8_len(s) <= max_chars then return s end
    local ext = s:match("(%.[^%.\\/]+)$") or ""
    if #ext > 10 then ext = "" end
    local stem = ext ~= "" and s:sub(1, #s - #ext) or s
    local keep = max_chars - utf8_len(ext) - 1
    if keep < 8 then
        return short_text(s, max_chars)
    end
    return utf8_sub_chars(stem, keep) .. "…" .. ext
end

local function toast(kind, source, text, duration, force)
    -- Suppress trivial echo toasts when the user just clicked a stay-open toggle/stepper inside ModernX's menu
    if not force and kind ~= "error" and kind ~= "warn" and mp.get_property_bool("user-data/modernx/silent-menu-click", false) then
        return
    end
    local msg = tostring(text or "")
    if msg:find("\n", 1, true) then
        local out = {}
        for line in (msg .. "\n"):gmatch("(.-)\n") do
            out[#out + 1] = short_text(line, 74)
        end
        msg = table.concat(out, "\n")
    else
        msg = short_text(msg, 74)
    end
    if duration then
        mp.commandv("script-message-to", "modernx", "modernx-toast", kind, source, msg, tostring(duration))
    else
        mp.commandv("script-message-to", "modernx", "modernx-toast", kind, source, msg)
    end
end

local function mx_picker_ready()
    return mp.get_property_bool("user-data/modernx/picker-ready", false)
end

local function open_mx_picker(payload)
    local json = utils.format_json(payload)
    if json then
        mp.commandv("script-message-to", "modernx", "open-picker", json)
        return true
    end
    return false
end

local function fmt_time(sec)
    if not sec or sec < 0 then sec = 0 end
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = math.floor(sec % 60)
    return h > 0 and string.format("%d:%02d:%02d", h, m, s) or string.format("%02d:%02d", m, s)
end

local function normalize_path(p)
    if not p or p == "" then return nil end
    if p:match("^[%a%+%-%.]+://") then return p end
    local abs = utils.join_path(mp.get_property("working-directory") or "", p)
    return is_windows and abs:gsub("/", "\\") or abs:gsub("/+", "/")
end

local qol_clear_dialogue_cache = nil

local function add_external_sub_clean(sub_path, reset_delay)
    if not sub_path or sub_path == "" then return end
    local norm_target = normalize_path(sub_path) or sub_path
    local target_key = path_key(norm_target)
    local tracks = mp.get_property_native("track-list") or {}
    for _, t in ipairs(tracks) do
        if t.type == "sub" and t.external and t["external-filename"] then
            local ep = normalize_path(t["external-filename"]) or t["external-filename"]
            if path_key(ep) == target_key then
                pcall(mp.commandv, "sub-remove", t.id)
            end
        end
    end
    mp.commandv("sub-add", sub_path, "select")
    if reset_delay then
        mp.set_property_number("sub-delay", 0)
    end
    mp.set_property_bool("sub-visibility", true)
    if qol_clear_dialogue_cache then qol_clear_dialogue_cache() end
end

local generic_folders = {
    downloads = true, videos = true, desktop = true, documents = true,
    movies = true, anime = true, shows = true, tv = true,
    series = true, media = true, temp = true, tmp = true,
}

local function sanitize(name)
    if not name then return "" end
    name = name:gsub('[<>:"/\\|%?%*]', "")
    name = name:gsub("%s+", " "):gsub("^%s+", ""):gsub("[%s%.]+$", "")
    return name
end

local function is_season_folder(name)
    if not name then return false end
    local l = name:lower()
    return l:match("^season%s*%d+") ~= nil
        or l:match("^s%d+$") ~= nil
        or l:match("^cour%s*%d+") ~= nil
        or l:match("^part%s*%d+") ~= nil
        or l == "specials" or l == "ova" or l == "ovas" or l == "extras"
end

local function clean_title(filename)
    if not filename or filename == "" then return "Unsorted" end
    local name = filename:gsub("%.[^%.]+$", "")
    name = name:gsub("%b[]", " "):gsub("%b()", " ")
    name = name:gsub("[%s_%-]+[Ss]%d+[Ee]%d+.*$", "")
    name = name:gsub("[%s_%-]+[Ee][Pp]?%s*%d+.*$", "")
    name = name:gsub("%s+%-%s+%d+.*$", "")
    if not name:find(" ") then name = name:gsub("[_%.]+", " ") end
    name = sanitize(name)
    if name == "" then name = sanitize(filename:gsub("%.[^%.]+$", "")) end
    return name ~= "" and name or "Unsorted"
end

local function compute_media_rel_folder()
    local path = mp.get_property("path") or ""
    local filename = mp.get_property("filename") or ""
    local title = mp.get_property("media-title") or ""

    if path == "" or path:match("^[%a%+%-%.]+://") then
        return clean_title(title ~= "" and title or filename)
    end

    local abs_path = normalize_path(path) or utils.join_path(mp.get_property("working-directory") or "", path)
    local parts = {}
    for p in abs_path:gsub("\\", "/"):gmatch("[^/]+") do parts[#parts + 1] = p end

    local parent = #parts >= 2 and parts[#parts - 1] or nil
    local grandparent = #parts >= 3 and parts[#parts - 2] or nil
    if is_windows then
        if parent and parent:match("^%a:$") then parent = nil end
        if grandparent and grandparent:match("^%a:$") then grandparent = nil end
    else
        local home_base = userprofile:match("([^/]+)$")
        if parent and home_base and parent == home_base then parent = nil end
        if grandparent and home_base and grandparent == home_base then grandparent = nil end
    end

    if parent and is_season_folder(parent) and grandparent and not generic_folders[grandparent:lower()] then
        local s, sn = sanitize(grandparent), sanitize(parent)
        if s ~= "" and sn ~= "" then return utils.join_path(s, sn) end
    end
    if parent and not generic_folders[parent:lower()] then
        local f = sanitize(parent)
        if f ~= "" then return f end
    end
    return clean_title(filename ~= "" and filename or title)
end

local function ensure_dir(dir)
    if not dir or dir == "" then return false end
    dir = native_path(dir)
    if utils.file_info(dir) then return true end
    local args = is_windows and { "cmd", "/c", "mkdir", dir } or { "mkdir", "-p", dir }
    local res = mp.command_native({
        name = "subprocess", playback_only = false,
        capture_stdout = true, capture_stderr = true,
        args = args,
    })
    return utils.file_info(dir) ~= nil or (res and res.status == 0)
end

local function open_folder_in_fm(dir)
    dir = native_path(dir)
    ensure_dir(dir)
    mp.command_native_async({
        name = "subprocess", playback_only = false, detach = true,
        args = is_windows and { "explorer.exe", dir } or { "xdg-open", dir },
    })
end

local function get_start_dir()
    local path = mp.get_property("path") or ""
    if path ~= "" and not path:match("^[%a%+%-%.]+://") then
        local abs = normalize_path(path)
        if abs then
            local dir = utils.split_path(abs)
            if dir and dir ~= "" then
                dir = dir:gsub("[\\/]+$", "")
                if dir == "" and not is_windows then dir = "/" end
                if utils.file_info(dir) then return dir end
            end
        end
    end
    local videos = native_path(utils.join_path(userprofile, "Videos"))
    if utils.file_info(videos) then return videos end
    if userprofile ~= "" then return userprofile end
    return is_windows and "" or "/"
end

-- =============================================================================
-- 0. Native Linux File Dialogs (kdialog / zenity) & Clipboard (Wayland / X11)
-- =============================================================================
if not is_windows then
    local MEDIA_KDIALOG = "Media Files (*.mkv *.mp4 *.m4v *.webm *.avi *.mov *.wmv *.flv *.ts *.m2ts *.mts *.mpg *.mpeg *.ogv *.3gp *.mp3 *.flac *.aac *.m4a *.ogg *.opus *.wav)|All Files (*)"
    local MEDIA_ZENITY  = "Media Files | *.mkv *.mp4 *.m4v *.webm *.avi *.mov *.wmv *.flv *.ts *.m2ts *.mts *.mpg *.mpeg *.ogv *.3gp *.mp3 *.flac *.aac *.m4a *.ogg *.opus *.wav"
    local SUB_KDIALOG   = "Subtitle Files (*.srt *.ass *.ssa *.vtt *.sub *.sup *.idx)|All Files (*)"
    local SUB_ZENITY    = "Subtitle Files | *.srt *.ass *.ssa *.vtt *.sub *.sup *.idx"
    local AUDIO_KDIALOG = "Audio Files (*.mp3 *.flac *.aac *.m4a *.ogg *.opus *.wav *.ac3 *.dts *.mka)|All Files (*)"
    local AUDIO_ZENITY  = "Audio Files | *.mp3 *.flac *.aac *.m4a *.ogg *.opus *.wav *.ac3 *.dts *.mka"

    local function run_dialog_chain(candidates, on_result)
        local function try_idx(i)
            local cmd = candidates[i]
            if not cmd then
                toast("warn", "qol-dialog", "No file dialog found — install kdialog or zenity", 4.0)
                return
            end
            mp.command_native_async({
                name = "subprocess",
                playback_only = false,
                capture_stdout = true,
                capture_stderr = true,
                args = cmd,
            }, function(ok, res)
                if not ok or (res and res.error_string == "init") then
                    try_idx(i + 1)
                    return
                end
                if not res or res.status ~= 0 then return end
                local out = (res.stdout or ""):gsub("^%s+", ""):gsub("%s+$", "")
                if out ~= "" then on_result(out) end
            end)
        end
        try_idx(1)
    end

    local function zenity_start_arg(dir)
        return "--filename=" .. ((dir == "/") and "/" or (dir .. "/"))
    end

    mp.add_key_binding(nil, "open-file", function()
        local start_dir = get_start_dir()
        run_dialog_chain({
            { "kdialog", "--title", "Open Media File", "--getopenfilename", start_dir, MEDIA_KDIALOG },
            { "zenity", "--file-selection", "--title=Open Media File", zenity_start_arg(start_dir), "--file-filter=" .. MEDIA_ZENITY, "--file-filter=All Files | *" },
        }, function(path)
            mp.commandv("loadfile", path, "replace")
        end)
    end)

    mp.add_key_binding(nil, "open-folder", function()
        local start_dir = get_start_dir()
        run_dialog_chain({
            { "kdialog", "--title", "Open Media Folder", "--getexistingdirectory", start_dir },
            { "zenity", "--file-selection", "--directory", "--title=Open Media Folder", zenity_start_arg(start_dir) },
        }, function(dir)
            mp.commandv("loadfile", dir, "replace")
        end)
    end)

    mp.add_key_binding(nil, "add-to-playlist", function()
        local start_dir = get_start_dir()
        run_dialog_chain({
            { "kdialog", "--title", "Add Files to Playlist", "--getopenfilename", "--multiple", "--separate-output", start_dir, MEDIA_KDIALOG },
            { "zenity", "--file-selection", "--multiple", "--separator=\n", "--title=Add Files to Playlist", zenity_start_arg(start_dir), "--file-filter=" .. MEDIA_ZENITY, "--file-filter=All Files | *" },
        }, function(out)
            local count = 0
            for line in out:gmatch("[^\r\n]+") do
                local p = line:gsub("^%s+", ""):gsub("%s+$", "")
                if p ~= "" then
                    mp.commandv("loadfile", p, "append-play")
                    count = count + 1
                end
            end
            if count > 0 then
                toast("success", "qol-dialog", string.format("Added %d item%s to playlist", count, count == 1 and "" or "s"), 2.4)
            end
        end)
    end)

    mp.add_key_binding(nil, "load-sub", function()
        if mp.get_property_bool("idle-active", true) then return end
        local start_dir = get_start_dir()
        run_dialog_chain({
            { "kdialog", "--title", "Load Subtitle File", "--getopenfilename", start_dir, SUB_KDIALOG },
            { "zenity", "--file-selection", "--title=Load Subtitle File", zenity_start_arg(start_dir), "--file-filter=" .. SUB_ZENITY, "--file-filter=All Files | *" },
        }, function(path)
            add_external_sub_clean(path, true)
            local _, fname = utils.split_path(path)
            toast("success", "qol-sub", "Loaded subtitle: " .. short_filename(fname or path, 44), 2.6)
        end)
    end)

    mp.add_key_binding(nil, "load-audio", function()
        if mp.get_property_bool("idle-active", true) then return end
        local start_dir = get_start_dir()
        run_dialog_chain({
            { "kdialog", "--title", "Load Audio Track", "--getopenfilename", start_dir, AUDIO_KDIALOG },
            { "zenity", "--file-selection", "--title=Load Audio Track", zenity_start_arg(start_dir), "--file-filter=" .. AUDIO_ZENITY, "--file-filter=All Files | *" },
        }, function(path)
            mp.commandv("audio-add", path, "select")
            local _, fname = utils.split_path(path)
            toast("success", "qol-audio", "Loaded audio track: " .. short_filename(fname or path, 44), 2.6)
        end)
    end)

    mp.add_key_binding(nil, "open-clipboard", function()
        local wayland = os.getenv("WAYLAND_DISPLAY")
        local cmds
        if wayland and wayland ~= "" then
            cmds = {
                { "wl-paste", "--no-newline" },
                { "xclip", "-o", "-selection", "clipboard" },
                { "xsel", "-ob" },
            }
        else
            cmds = {
                { "xclip", "-o", "-selection", "clipboard" },
                { "xsel", "-ob" },
                { "wl-paste", "--no-newline" },
            }
        end

        local function try_clip(i)
            local cmd = cmds[i]
            if not cmd then
                toast("warn", "qol-clip", "Clipboard tool not found — install wl-clipboard (Wayland) or xclip/xsel (X11)", 4.2)
                return
            end
            mp.command_native_async({
                name = "subprocess",
                playback_only = false,
                capture_stdout = true,
                capture_stderr = true,
                args = cmd,
            }, function(ok, res)
                if not ok or (res and res.error_string == "init") then
                    try_clip(i + 1)
                    return
                end
                if not res or res.status ~= 0 then
                    toast("warn", "qol-clip", "Clipboard is empty", 2.2)
                    return
                end
                local raw_clip = (res.stdout or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
                local function decode_file_uri(u)
                    local p = u:match("^file://localhost(/.*)$") or u:match("^file://(/.*)$")
                    if not p then return nil end
                    return (p:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
                end
                local local_files = {}
                local first_url = nil
                for line in raw_clip:gmatch("[^\n]+") do
                    local s = line:gsub("^%s+", ""):gsub("%s+$", "")
                    s = s:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
                    if s ~= "" then
                        local fp = decode_file_uri(s)
                        if fp and utils.file_info(fp) then
                            local_files[#local_files + 1] = fp
                        elseif utils.file_info(s) then
                            local_files[#local_files + 1] = s
                        elseif not first_url and s:match("^[%a%+%-%.]+://%S+") then
                            first_url = s
                        end
                    end
                end
                if #local_files > 0 then
                    mp.commandv("loadfile", local_files[1], "replace")
                    for idx = 2, #local_files do
                        mp.commandv("loadfile", local_files[idx], "append")
                    end
                    if #local_files > 1 then
                        toast("info", "qol-clip", string.format("Opened %d files from clipboard", #local_files), 2.6)
                    else
                        toast("info", "qol-clip", "Opening from clipboard...", 2.4)
                    end
                elseif first_url then
                    mp.commandv("loadfile", first_url, "replace")
                    toast("info", "qol-clip", "Opening from clipboard...", 2.4)
                elseif raw_clip:match("%S") then
                    toast("warn", "qol-clip", "Clipboard does not contain a valid URL or file path", 2.8)
                else
                    toast("warn", "qol-clip", "Clipboard is empty", 2.2)
                end
            end)
        end
        try_clip(1)
    end)
end

-- =============================================================================
-- 1. Auto-Remember External Subtitles (+ delay, debounced & LRU-capped at 500)
-- =============================================================================
do
    local sub_history_path = mp.command_native({ "expand-path", "~~/sub_history.json" })
    local sub_history = read_json_file(sub_history_path) or {}
    local current_video_key = nil
    local restoring_sub = false
    local save_timer = nil
    local MAX_SUB_HISTORY = 500

    local function prune_sub_history()
        local keys = {}
        for k, v in pairs(sub_history) do
            if type(v) == "table" and v.sub then
                keys[#keys + 1] = { k = k, ts = tonumber(v.ts) or 0 }
            else
                sub_history[k] = nil
            end
        end
        if #keys <= MAX_SUB_HISTORY then return end
        table.sort(keys, function(a, b) return a.ts > b.ts end)
        for i = MAX_SUB_HISTORY + 1, #keys do
            sub_history[keys[i].k] = nil
        end
    end

    local function get_active_external_sub()
        local tracks = mp.get_property_native("track-list") or {}
        for _, t in ipairs(tracks) do
            if t.type == "sub" and t.selected and t.external and t["external-filename"] then
                local raw = t["external-filename"]
                -- Only remember real local subtitle files (skip expiring YouTube edl:// or http:// URLs)
                if not raw:match("^[%a%+%-%.]+://") then
                    return normalize_path(raw)
                end
            end
        end
        return nil
    end

    local function record_current_sub()
        if restoring_sub or not current_video_key then return end
        local ext_sub = get_active_external_sub()
        if ext_sub then
            local delay = mp.get_property_number("sub-delay", 0)
            local prev = sub_history[current_video_key]
            if not prev or prev.sub ~= ext_sub or math.abs((prev.delay or 0) - delay) > 0.01 then
                sub_history[current_video_key] = { sub = ext_sub, delay = delay, ts = os.time() }
                prune_sub_history()
                write_json_file(sub_history_path, sub_history)
            end
        end
    end

    local function schedule_record_sub(delay_sec)
        if save_timer then save_timer:kill() end
        save_timer = mp.add_timeout(delay_sec or 0.5, function()
            save_timer = nil
            record_current_sub()
        end)
    end

    mp.register_event("file-loaded", function()
        current_video_key = normalize_path(mp.get_property("path") or "")
        if not current_video_key then return end

        local saved = sub_history[current_video_key]
        if saved and saved.sub and utils.file_info(saved.sub) then
            saved.ts = os.time()
            local tracks = mp.get_property_native("track-list") or {}
            local already_id = nil
            for _, t in ipairs(tracks) do
                if t.type == "sub" and t.external and t["external-filename"] then
                    if path_key(normalize_path(t["external-filename"])) == path_key(saved.sub) then
                        already_id = t.id
                        break
                    end
                end
            end

            restoring_sub = true
            if already_id then
                mp.set_property_number("sid", already_id)
            else
                mp.commandv("sub-add", saved.sub, "select")
            end
            if saved.delay and math.abs(saved.delay) > 0.01 then
                mp.set_property_number("sub-delay", saved.delay)
            end
            local _, sub_name = utils.split_path(saved.sub)
            toast("success", "qol-sub", "Loaded saved subtitle: " .. short_filename(sub_name or saved.sub, 42), 3.0)
            mp.add_timeout(0.6, function() restoring_sub = false end)
        end
    end)

    mp.observe_property("sid", "native", function() schedule_record_sub(0.3) end)
    mp.observe_property("sub-delay", "number", function() if not restoring_sub then schedule_record_sub(0.6) end end)
    mp.register_event("shutdown", record_current_sub)

    mp.add_key_binding(nil, "sub-delay-reset", function()
        if mp.get_property_bool("idle-active", true) then return end
        mp.set_property_number("sub-delay", 0)
        record_current_sub()
        toast("info", "qol-sub", "Subtitle Sync: Reset (0.0s)", 2.0)
    end)
end

-- =============================================================================
-- 2. Series / Season Screenshot Organizer
-- =============================================================================
do
    local function take_screenshot(mode)
        if mp.get_property_bool("idle-active", true) then return end
        local rel = compute_media_rel_folder()
        local target = utils.join_path(ss_base_dir, rel)
        if ensure_dir(target) then
            mp.set_property("screenshot-directory", target)
        else
            ensure_dir(ss_base_dir)
            mp.set_property("screenshot-directory", ss_base_dir)
            rel = ""
        end
        mp.commandv("async", "screenshot", mode or "subtitles")
        local label = rel ~= "" and ("mpv Screenshots" .. path_sep .. (is_windows and rel:gsub("/", "\\") or rel)) or "mpv Screenshots"
        toast("success", "qol-ss", "Screenshot" .. (mode == "video" and " (no subs)" or "") .. " saved to " .. short_text(label, 42), 2.5)
    end

    mp.add_key_binding(nil, "screenshot", function() take_screenshot("subtitles") end)
    mp.add_key_binding(nil, "screenshot-video", function() take_screenshot("video") end)
    mp.add_key_binding(nil, "open-screenshots", function()
        open_folder_in_fm(ss_base_dir)
    end)
end

-- =============================================================================
-- 3. Undo / Redo Accidental Seek
-- =============================================================================
do
    local undo_stack, redo_stack = {}, {}
    local last_pos = nil
    local internal_seek = false

    mp.register_event("file-loaded", function()
        undo_stack, redo_stack = {}, {}
        last_pos = mp.get_property_number("time-pos", 0)
        internal_seek = false
    end)

    register_time_pos_listener(function(val)
        if not qol_is_seeking then
            if last_pos == nil or math.abs(val - last_pos) < 2.0 then
                last_pos = val
            end
        end
    end)

    mp.register_event("seek", function()
        if internal_seek then
            internal_seek = false
            last_pos = mp.get_property_number("time-pos", last_pos)
            return
        end
        if last_pos ~= nil then
            local top = undo_stack[#undo_stack]
            if top == nil or math.abs(top - last_pos) >= 1.5 then
                undo_stack[#undo_stack + 1] = last_pos
                if #undo_stack > 50 then table.remove(undo_stack, 1) end
                redo_stack = {}
            end
        end
        last_pos = mp.get_property_number("time-pos", last_pos)
    end)

    mp.add_key_binding(nil, "undo-seek", function()
        if #undo_stack == 0 then toast("warn", "qol-seek", "Nothing to undo", 1.5); return end
        local cur = mp.get_property_number("time-pos", 0)
        local target = table.remove(undo_stack)
        redo_stack[#redo_stack + 1] = cur
        internal_seek = true
        last_pos = target
        mp.commandv("seek", target, "absolute", "exact")
        toast("info", "qol-seek", "Undo seek -> " .. fmt_time(target), 2.0)
    end)

    mp.add_key_binding(nil, "redo-seek", function()
        if #redo_stack == 0 then toast("warn", "qol-seek", "Nothing to redo", 1.5); return end
        local cur = mp.get_property_number("time-pos", 0)
        local target = table.remove(redo_stack)
        undo_stack[#undo_stack + 1] = cur
        internal_seek = true
        last_pos = target
        mp.commandv("seek", target, "absolute", "exact")
        toast("info", "qol-seek", "Redo seek -> " .. fmt_time(target), 2.0)
    end)
end

-- =============================================================================
-- 4. Audio Presets (Default / Cinema 5.1->2.0 / Headphone Spatial / Night / Dialogue)
-- =============================================================================
do
    local audio_presets = {
        default = {
            label = "Audio: Default (Flat)",
            filter = nil,
        },
        downmix = {
            label = "Audio: Cinema 5.1→2.0 Downmix",
            filter_fn = function()
                local ch = mp.get_property_number("audio-params/channel-count", 2) or 2
                if ch >= 5 then
                    return "@notty-audio:lavfi=[pan=stereo|FL=0.5*FC+0.707*FL+0.25*LFE+0.5*BL+0.5*SL-0.2*BR-0.2*SR|FR=0.5*FC+0.707*FR+0.25*LFE+0.5*BR+0.5*SR-0.2*BL-0.2*SL]",
                        "Audio: Cinema 5.1→2.0 Downmix"
                end
                return "@notty-audio:lavfi=[equalizer=f=90:t=q:w=0.8:g=2,equalizer=f=3000:t=q:w=1.0:g=1.5,alimiter=limit=0.95]",
                    "Audio: Cinema Downmix (stereo warmth)"
            end,
        },
        headphone = {
            label = "Audio: Headphone Spatial",
            filter = "@notty-audio:lavfi=[pan=stereo|FL=0.82*FL+0.18*FR|FR=0.82*FR+0.18*FL]",
        },
        night = {
            label = "Audio: Night Mode",
            filter = "@notty-audio:lavfi=[acompressor=threshold=-20dB:ratio=4:attack=15:release=200:makeup=2,dynaudnorm=f=150:g=15:m=6]",
        },
        dialogue = {
            label = "Audio: Dialogue Boost",
            filter = "@notty-audio:lavfi=[highpass=f=120,equalizer=f=2200:t=q:w=1.2:g=4.5,acompressor=threshold=-18dB:ratio=2.5:attack=10:release=120]",
        },
    }
    local order = { "default", "downmix", "headphone", "night", "dialogue" }
    local current = "default"

    local function set_audio_preset(mode)
        if mode == "voice" then mode = "dialogue" end
        local p = audio_presets[mode]
        if not p then return end
        remove_filter_if_present("af", "notty-audio")
        remove_filter_if_present("af", "qolaudio")
        local filt, lbl = p.filter, p.label
        if p.filter_fn then
            filt, lbl = p.filter_fn()
        end
        if filt then
            mp.commandv("af", "add", filt)
        end
        current = mode
        mp.set_property("user-data/qol/audio-preset", mode)
        toast(mode == "default" and "info" or "success", "qol-audio", lbl, 2.2)
    end

    mp.add_key_binding(nil, "audio-default",   function() set_audio_preset("default") end)
    mp.add_key_binding(nil, "audio-downmix",   function() set_audio_preset("downmix") end)
    mp.add_key_binding(nil, "audio-headphone", function() set_audio_preset("headphone") end)
    mp.add_key_binding(nil, "audio-night",     function() set_audio_preset("night") end)
    mp.add_key_binding(nil, "audio-dialogue",  function() set_audio_preset("dialogue") end)
    mp.add_key_binding(nil, "audio-voice",     function() set_audio_preset("dialogue") end)
    mp.add_key_binding(nil, "audio-cycle", function()
        for i, m in ipairs(order) do
            if m == current then
                set_audio_preset(order[(i % #order) + 1])
                return
            end
        end
        set_audio_preset("downmix")
    end)
end

-- =============================================================================
-- 5. Anime4K Fast Shader Presets (+ Auto-Detect Anime & 4K auto-sync), Debanding & Picture Controls
-- =============================================================================
do
    local shader_sep = is_windows and ";" or ":"
    local shader_presets = {
        crisp = {
            label = "Anime4K: Mode A (Fast — Crisp)",
            list = table.concat({
                "~~/shaders/Anime4K_Clamp_Highlights.glsl",
                "~~/shaders/Anime4K_Restore_CNN_M.glsl",
                "~~/shaders/Anime4K_Upscale_CNN_x2_M.glsl",
                "~~/shaders/Anime4K_AutoDownscalePre_x2.glsl",
                "~~/shaders/Anime4K_AutoDownscalePre_x4.glsl",
                "~~/shaders/Anime4K_Upscale_CNN_x2_S.glsl",
            }, shader_sep),
        },
        soft = {
            label = "Anime4K: Mode B (Fast — Soft)",
            list = table.concat({
                "~~/shaders/Anime4K_Clamp_Highlights.glsl",
                "~~/shaders/Anime4K_Restore_CNN_Soft_M.glsl",
                "~~/shaders/Anime4K_Upscale_CNN_x2_M.glsl",
                "~~/shaders/Anime4K_AutoDownscalePre_x2.glsl",
                "~~/shaders/Anime4K_AutoDownscalePre_x4.glsl",
                "~~/shaders/Anime4K_Upscale_CNN_x2_S.glsl",
            }, shader_sep),
        },
    }

    local auto_shader_applied = false
    local auto_shader_timer = nil

    local function shaders_installed()
        local p = mp.command_native({ "expand-path", "~~/shaders/Anime4K_Restore_CNN_M.glsl" })
        return p ~= nil and utils.file_info(p) ~= nil
    end

    local function set_shader_mode(mode, is_auto)
        if mode == "off" then
            mp.commandv("no-osd", "change-list", "glsl-shaders", "clr", "")
            mp.set_property("user-data/qol/shader-mode", "off")
            if not is_auto then
                auto_shader_applied = false
                toast("info", "qol-shader", "Anime4K Shaders: OFF (Default)", 2.2)
            else
                auto_shader_applied = false
            end
        elseif shader_presets[mode] then
            local w = mp.get_property_number("width", 0) or 0
            local h = mp.get_property_number("height", 0) or 0
            if w >= 2560 or h >= 1440 then
                if not is_auto then
                    toast("warn", "qol-shader", "Skipped Anime4K on 1440p/4K video to keep playback smooth", 3.0)
                end
                return
            end
            mp.commandv("no-osd", "change-list", "glsl-shaders", "set", shader_presets[mode].list)
            mp.set_property("user-data/qol/shader-mode", mode)
            if is_auto then
                auto_shader_applied = true
                toast("success", "qol-shader", "Auto-Shader: Anime4K Crisp (Anime detected)", 2.6)
            else
                auto_shader_applied = false
                toast("success", "qol-shader", shader_presets[mode].label, 2.2)
            end
        end
    end

    local ANIME_GROUPS = {
        "subsplease", "erai-raws", "judas", "ember", "asw", "gjm", "mtbb",
        "beatrice-raws", "vodes", "yameii", "varyg", "horriblesubs",
        "commie", "coalgirls", "anime time", "kamigami", "reinforce",
    }

    local function compute_anime_score()
        local raw_path = mp.get_property("path") or ""
        if raw_path == "" or raw_path:match("^[%a%+%-%.]+://") then return 0 end
        local fname = (mp.get_property("filename") or ""):lower()
        local full_low = (normalize_path(raw_path) or raw_path):lower():gsub("\\", "/")
        local score = 0

        -- 1. Path / parent folder anime keywords
        for _, kw in ipairs({ "/anime/", "/donghua/", "/ova/", "/fansub", "nyaa", "crunchyroll", "hidive" }) do
            if full_low:find(kw, 1, true) then
                score = score + 2
                break
            end
        end

        -- 2. Leading fansub bracket tag + episode marker
        if fname:match("^%[[^%]]+%]") and (fname:find(" %- %d%d") or fname:find("s%d%de%d%d") or fname:find("%f[%a]ova%f[%A]") or fname:find("%f[%a]ep%s*%d")) then
            score = score + 2
        end

        -- 3. Known anime fansub / encode groups
        for _, grp in ipairs(ANIME_GROUPS) do
            if fname:find(grp, 1, true) then
                score = score + 3
                break
            end
        end

        -- 4. Track & attachment signals (ASS/SSA subs + CJK audio + font attachments)
        local tracks = mp.get_property_native("track-list") or {}
        local has_ass, has_cjk_audio = false, false
        for _, t in ipairs(tracks) do
            if t.type == "sub" and not t.external then
                local c = tostring(t.codec or ""):lower()
                if c == "ass" or c == "ssa" then has_ass = true end
            elseif t.type == "audio" then
                local l = tostring(t.lang or ""):lower()
                if l == "jpn" or l == "ja" or l == "zho" or l == "chi" or l == "kor" or l == "ko" then
                    has_cjk_audio = true
                end
            end
        end
        if has_ass then score = score + 1 end
        if has_cjk_audio then score = score + 1 end
        if has_ass and has_cjk_audio then score = score + 1 end

        -- 5. OP / ED chapters present
        local chs = mp.get_property_native("chapter-list") or {}
        for _, ch in ipairs(chs) do
            local ct = tostring(ch.title or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
            if ct == "op" or ct == "ed" or ct == "opening" or ct == "ending" or ct:match("^op%s*%d*$") or ct:match("^ed%s*%d*$") then
                score = score + 1
                break
            end
        end

        return score
    end

    local function evaluate_auto_shader()
        if mp.get_property_bool("idle-active", true) then return end
        if not prefs.auto_shader or not shaders_installed() then return end
        local w = mp.get_property_number("width", 0) or 0
        local h = mp.get_property_number("height", 0) or 0
        if w >= 2560 or h >= 1440 then
            if auto_shader_applied then set_shader_mode("off", true) end
            return
        end
        local score = compute_anime_score()
        if score >= 3 then
            local cur = mp.get_property_native("user-data/qol/shader-mode") or "off"
            if cur == "off" then
                set_shader_mode("crisp", true)
            end
        else
            if auto_shader_applied then
                set_shader_mode("off", true)
            end
        end
    end

    mp.register_event("file-loaded", function()
        if auto_shader_timer then auto_shader_timer:kill(); auto_shader_timer = nil end
        if not prefs.auto_shader then return end
        local expected = mp.get_property("path") or ""
        auto_shader_timer = mp.add_timeout(0.28, function()
            auto_shader_timer = nil
            if (mp.get_property("path") or "") == expected then
                evaluate_auto_shader()
            end
        end)
    end)

    -- Keep menu state synced if [4K-Safe] auto-profile clears or restores glsl-shaders
    mp.observe_property("glsl-shaders", "native", function(_, list)
        if not list or #list == 0 then
            mp.set_property("user-data/qol/shader-mode", "off")
            return
        end
        local joined = table.concat(list, is_windows and ";" or ":")
        if joined:find("Anime4K_Restore_CNN_Soft_M.glsl", 1, true) then
            mp.set_property("user-data/qol/shader-mode", "soft")
        elseif joined:find("Anime4K_Restore_CNN_M.glsl", 1, true) then
            mp.set_property("user-data/qol/shader-mode", "crisp")
        end
    end)

    mp.add_key_binding(nil, "shader-crisp", function() set_shader_mode("crisp", false) end)
    mp.add_key_binding(nil, "shader-soft",  function() set_shader_mode("soft", false) end)
    mp.add_key_binding(nil, "shader-off",   function() set_shader_mode("off", false) end)
    mp.add_key_binding(nil, "toggle-auto-shader", function()
        prefs.auto_shader = not prefs.auto_shader
        save_prefs()
        mp.set_property_bool("user-data/qol/auto-shader", prefs.auto_shader)
        toast(prefs.auto_shader and "success" or "info", "qol-shader",
            "Auto-Detect Anime Shaders: " .. (prefs.auto_shader and "ON" or "OFF"), 2.4)
        if prefs.auto_shader then
            evaluate_auto_shader()
        elseif auto_shader_applied then
            set_shader_mode("off", true)
        end
    end)

    mp.add_key_binding(nil, "deband", function()
        mp.commandv("no-osd", "cycle", "deband")
        local on = mp.get_property_bool("deband", false)
        toast(on and "success" or "info", "qol-deband", "Debanding: " .. (on and "ON" or "OFF"), 2.0)
    end)

    local function adjust_pic(prop, label, delta)
        local val = mp.get_property_number(prop, 0) + delta
        if val > 100 then val = 100 elseif val < -100 then val = -100 end
        mp.set_property_number(prop, val)
        toast("info", "qol-pic", string.format("%s: %+d", label, val), 1.8)
    end

    mp.add_key_binding(nil, "bright-up",   function() adjust_pic("brightness", "Brightness", 5) end)
    mp.add_key_binding(nil, "bright-down", function() adjust_pic("brightness", "Brightness", -5) end)
    mp.add_key_binding(nil, "contrast-up",   function() adjust_pic("contrast", "Contrast", 5) end)
    mp.add_key_binding(nil, "contrast-down", function() adjust_pic("contrast", "Contrast", -5) end)
    mp.add_key_binding(nil, "sat-up",      function() adjust_pic("saturation", "Saturation", 5) end)
    mp.add_key_binding(nil, "sat-down",    function() adjust_pic("saturation", "Saturation", -5) end)
    mp.add_key_binding(nil, "gamma-up",    function() adjust_pic("gamma", "Gamma", 5) end)
    mp.add_key_binding(nil, "gamma-down",  function() adjust_pic("gamma", "Gamma", -5) end)
    mp.add_key_binding(nil, "pic-reset", function()
        mp.set_property_number("brightness", 0)
        mp.set_property_number("contrast", 0)
        mp.set_property_number("saturation", 0)
        mp.set_property_number("gamma", 0)
        toast("info", "qol-pic", "Picture settings reset to default", 2.0)
    end)
end

-- =============================================================================
-- 6. Interactive Skip Intro / Credits + OP/ED Seekbar Bands + Smart 'k'
-- =============================================================================
do
    local skip_segments = {}
    local skipped_chapters = {}
    local dismissed_keys = {}
    local active_skip = nil
    local last_active_key = ""

    local function classify_chapter(title)
        if not title or title == "" then return nil, nil, false end
        if title:find("%[SponsorBlock%]") then return nil, nil, false end
        local t = title:lower():gsub("^%s+", ""):gsub("%s+$", "")
        if t == "op" or t == "opening" or t == "intro" or t == "title sequence" or t == "opening credits"
            or t:match("^op%s*%d*$") or t:match("^opening%s") or t:find("opening%s+theme")
            or title:find("オープニング", 1, true) then
            local exact = (t == "op" or t == "opening" or t == "intro" or t == "title sequence" or t:match("^op%s*%d*$") ~= nil)
            return "intro", "Skip Intro", exact
        end
        if t == "ed" or t == "ending" or t == "credits" or t == "end credits" or t == "outro"
            or t:match("^ed%s*%d*$") or t:match("^ending%s") or t:find("ending%s+theme")
            or title:find("エンディング", 1, true) then
            local exact = (t == "ed" or t == "ending" or t == "credits" or t == "end credits" or t == "outro" or t:match("^ed%s*%d*$") ~= nil)
            return "credits", "Skip Credits", exact
        end
        if t == "recap" or t:match("^recap%s") or t:find("previously on", 1, true) then
            return "recap", "Skip Recap", true
        end
        if t == "preview" or t:match("^preview%s") or t:find("next episode", 1, true)
            or t:find("next time", 1, true) or title:find("予告", 1, true) then
            return "preview", "Skip Preview", true
        end
        return nil, nil, false
    end

    local function seg_key(seg)
        return seg and string.format("%s:%.1f", seg.kind or "", seg.start or 0) or ""
    end

    local function publish_active_skip(seg)
        local key = seg_key(seg)
        if key == last_active_key then return end
        last_active_key = key
        active_skip = seg
        if seg then
            mp.set_property("user-data/qol/active-skip", utils.format_json(seg) or "")
        else
            mp.set_property("user-data/qol/active-skip", "")
        end
    end

    local function rebuild_skip_segments()
        skip_segments = {}
        local chapters = mp.get_property_native("chapter-list") or {}
        local dur = mp.get_property_number("duration", 0) or 0
        for i, ch in ipairs(chapters) do
            local kind, label, exact = classify_chapter(ch.title)
            if kind then
                local s = tonumber(ch.time) or 0
                local next_ch = chapters[i + 1]
                local e = next_ch and (tonumber(next_ch.time) or dur) or dur
                local len = e - s
                local valid = (len >= 5 and len <= 240) or (exact and len >= 3 and len <= 300)
                if valid and e > s then
                    skip_segments[#skip_segments + 1] = {
                        start = s,
                        stop = e,
                        kind = kind,
                        label = label,
                    }
                end
            end
        end
        if #skip_segments > 0 then
            mp.set_property("user-data/qol/skip-segments", utils.format_json(skip_segments) or "")
        else
            mp.set_property("user-data/qol/skip-segments", "")
        end
        publish_active_skip(nil)
    end

    local function update_active_skip(pos)
        if not pos or #skip_segments == 0 or mp.get_property_bool("idle-active", true) then
            publish_active_skip(nil)
            return
        end
        for _, seg in ipairs(skip_segments) do
            if pos >= seg.start and pos < (seg.stop - 0.5) then
                local k = seg_key(seg)
                if not dismissed_keys[k] then
                    publish_active_skip(seg)
                else
                    publish_active_skip(nil)
                end
                return
            end
        end
        publish_active_skip(nil)
    end

    local function perform_skip(seg)
        if not seg then return false end
        local dur = mp.get_property_number("duration", 0) or 0
        dismissed_keys[seg_key(seg)] = true
        publish_active_skip(nil)
        if dur > 0 and seg.stop >= (dur - 0.5) then
            mp.commandv("playlist-next", "weak")
        else
            mp.commandv("seek", seg.stop, "absolute", "exact")
        end
        local name = (seg.label or "Segment"):gsub("^Skip%s+", "")
        toast("info", "qol-skip", "Skipped " .. name .. " (Ctrl+Z to undo)", 2.4)
        return true
    end

    mp.register_event("file-loaded", function()
        skipped_chapters = {}
        dismissed_keys = {}
        rebuild_skip_segments()
        update_active_skip(mp.get_property_number("time-pos", 0))
    end)
    mp.register_event("end-file", function()
        skip_segments = {}
        dismissed_keys = {}
        mp.set_property("user-data/qol/skip-segments", "")
        publish_active_skip(nil)
    end)

    mp.observe_property("chapter-list", "native", function()
        rebuild_skip_segments()
        update_active_skip(mp.get_property_number("time-pos", 0))
    end)

    mp.observe_property("duration", "number", function(_, d)
        if d and d > 0 and #skip_segments == 0 then
            rebuild_skip_segments()
            update_active_skip(mp.get_property_number("time-pos", 0))
        end
    end)

    register_time_pos_listener(function(pos)
        update_active_skip(pos)
    end)

    mp.observe_property("chapter", "number", function(_, idx)
        update_active_skip(mp.get_property_number("time-pos", 0))
        if not prefs.auto_skip_oped or idx == nil or idx < 0 then return end
        if skipped_chapters[idx] then return end
        local chapters = mp.get_property_native("chapter-list") or {}
        local ch = chapters[idx + 1]
        if not ch then return end
        local kind = classify_chapter(ch.title)
        if kind ~= "intro" and kind ~= "credits" then return end

        local next_ch = chapters[idx + 2]
        local dur = mp.get_property_number("duration", 0) or 0
        local target = next_ch and next_ch.time or dur
        local seg_len = target - (ch.time or 0)

        -- Safety check: only auto-skip realistic OP/ED lengths (20s to 160s)
        if seg_len >= 20 and seg_len <= 160 then
            skipped_chapters[idx] = true
            if next_ch then
                mp.commandv("seek", next_ch.time, "absolute", "exact")
            else
                mp.commandv("playlist-next", "weak")
            end
            toast("info", "qol-skip", "Auto-skipped " .. ch.title .. " (Ctrl+Z to undo)", 2.8)
        end
    end)

    mp.register_script_message("skip-active-segment", function()
        if active_skip then perform_skip(active_skip) end
    end)

    mp.register_script_message("dismiss-active-skip", function()
        if active_skip then
            dismissed_keys[seg_key(active_skip)] = true
            publish_active_skip(nil)
        end
    end)

    mp.add_key_binding(nil, "skip-op", function()
        if mp.get_property_bool("idle-active", true) then return end
        if active_skip and perform_skip(active_skip) then return end
        -- Also check if cursor is inside a dismissed skip segment when pressing 'k' explicitly
        local pos = mp.get_property_number("time-pos", 0) or 0
        for _, seg in ipairs(skip_segments) do
            if pos >= seg.start and pos < (seg.stop - 0.5) then
                perform_skip(seg)
                return
            end
        end
        mp.commandv("seek", 85, "relative", "exact")
        toast("info", "qol-skip", "Skipped +85s (Ctrl+Z to undo)", 2.2)
    end)

    mp.add_key_binding(nil, "toggle-auto-skip-oped", function()
        prefs.auto_skip_oped = not prefs.auto_skip_oped
        save_prefs()
        mp.set_property_bool("user-data/qol/auto-skip-oped", prefs.auto_skip_oped)
        toast(prefs.auto_skip_oped and "success" or "info", "qol-skip",
            "Auto-Skip OP/ED Chapters: " .. (prefs.auto_skip_oped and "ON" or "OFF"), 2.4)
    end)
end

-- =============================================================================
-- 7. Auto-Pause on Minimize
-- =============================================================================
do
    local paused_by_minimize = false

    mp.observe_property("window-minimized", "bool", function(_, minimized)
        if not prefs.auto_pause_minimize or mp.get_property_bool("idle-active", true) then return end
        if minimized then
            if not mp.get_property_bool("pause", false) then
                mp.set_property_bool("pause", true)
                paused_by_minimize = true
            end
        else
            if paused_by_minimize then
                mp.set_property_bool("pause", false)
                paused_by_minimize = false
            end
        end
    end)

    mp.add_key_binding(nil, "toggle-auto-pause", function()
        prefs.auto_pause_minimize = not prefs.auto_pause_minimize
        save_prefs()
        mp.set_property_bool("user-data/qol/auto-pause-minimize", prefs.auto_pause_minimize)
        toast(prefs.auto_pause_minimize and "success" or "info", "qol-min",
            "Auto-Pause on Minimize: " .. (prefs.auto_pause_minimize and "ON" or "OFF"), 2.2)
    end)
end

-- =============================================================================
-- 8. YouTube SponsorBlock (with ModernX Seekbar Highlights)
-- =============================================================================
do
    local segments = {}
    local skipped_ids = {}
    local active_vid = nil

    local cat_labels = {
        sponsor = "Sponsor",
        selfpromo = "Self-Promo",
        interaction = "Interaction Reminder",
        intro = "Intro",
        outro = "Outro",
    }

    local function extract_yt_id(path)
        if not path or not path:find("^https?://") then return nil end
        return path:match("[?&]v=([%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-])")
            or path:match("youtu%.be/([%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-])")
            or path:match("youtube%.com/shorts/([%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-][%w_%-])")
    end

    local function push_segments_to_modernx()
        if #segments == 0 then return end
        local chapters = mp.get_property_native("chapter-list") or {}
        local merged = {}
        for _, ch in ipairs(chapters) do
            if not (ch.title and ch.title:find("%[SponsorBlock%]")) then
                merged[#merged + 1] = ch
            end
        end
        for _, seg in ipairs(segments) do
            merged[#merged + 1] = { title = "[SponsorBlock]: " .. seg.category .. " start", time = seg.start_t }
            merged[#merged + 1] = { title = "[SponsorBlock]: " .. seg.category .. " end",   time = seg.end_t }
        end
        table.sort(merged, function(a, b) return (a.time or 0) < (b.time or 0) end)
        mp.set_property_native("chapter-list", merged)
        mp.commandv("script-message", "sponsorblock-done")
    end

    local function strip_sponsorblock_chapters()
        local chapters = mp.get_property_native("chapter-list") or {}
        local cleaned = {}
        local removed = false
        for _, ch in ipairs(chapters) do
            if ch.title and ch.title:find("%[SponsorBlock%]") then
                removed = true
            else
                cleaned[#cleaned + 1] = ch
            end
        end
        if removed then
            mp.set_property_native("chapter-list", cleaned)
            mp.commandv("script-message", "sponsorblock-done")
        end
    end

    mp.register_event("file-loaded", function()
        segments = {}
        skipped_ids = {}
        active_vid = extract_yt_id(mp.get_property("path") or "")
        if not active_vid or not prefs.sponsorblock then return end

        local vid = active_vid
        local url = "https://sponsor.ajay.app/api/skipSegments?videoID=" .. vid
            .. "&categories=%5B%22sponsor%22,%22selfpromo%22,%22interaction%22,%22intro%22,%22outro%22%5D"
        mp.command_native_async({
            name = "subprocess",
            playback_only = true,
            capture_stdout = true,
            capture_stderr = true,
            args = { curl_exe, "-sL", "--max-time", "8", url },
        }, function(ok, res)
            if not prefs.sponsorblock or not ok or not res or res.status ~= 0 or vid ~= active_vid then return end
            local parsed = utils.parse_json(res.stdout or "")
            if type(parsed) ~= "table" or #parsed == 0 then return end
            segments = {}
            for _, item in ipairs(parsed) do
                if type(item.segment) == "table" and item.segment[1] and item.segment[2] then
                    segments[#segments + 1] = {
                        id = item.UUID or tostring(item.segment[1]),
                        category = item.category or "sponsor",
                        start_t = tonumber(item.segment[1]),
                        end_t = tonumber(item.segment[2]),
                    }
                end
            end
            push_segments_to_modernx()
        end)
    end)

    register_time_pos_listener(function(pos)
        if not prefs.sponsorblock or #segments == 0 then return end
        for _, seg in ipairs(segments) do
            if not skipped_ids[seg.id] and pos >= seg.start_t and pos < (seg.end_t - 0.5) then
                skipped_ids[seg.id] = true
                mp.commandv("seek", seg.end_t, "absolute", "exact")
                local label = cat_labels[seg.category] or seg.category
                toast("info", "qol-sb", "SponsorBlock: Skipped " .. label .. " (Ctrl+Z to undo)", 2.8)
                return
            end
        end
    end)

    mp.add_key_binding(nil, "toggle-sponsorblock", function()
        prefs.sponsorblock = not prefs.sponsorblock
        save_prefs()
        mp.set_property_bool("user-data/qol/sponsorblock", prefs.sponsorblock)
        if not prefs.sponsorblock then
            segments = {}
            skipped_ids = {}
            strip_sponsorblock_chapters()
        end
        toast(prefs.sponsorblock and "success" or "info", "qol-sb",
            "YouTube SponsorBlock: " .. (prefs.sponsorblock and "ON" or "OFF"), 2.2)
    end)
end

-- =============================================================================
-- 9. Clip & GIF Exporter (FFmpeg, from A-B Loop -> Pictures\mpv Clips\)
-- =============================================================================
do
    local function get_ab_range()
        local a = mp.get_property_number("ab-loop-a")
        local b = mp.get_property_number("ab-loop-b")
        if not a or not b then
            toast("warn", "qol-clip", "Set A-B Loop first (press 'l' at start, then 'l' at end)", 3.5)
            return nil, nil
        end
        if b < a then a, b = b, a end
        if (b - a) < 0.2 then
            toast("warn", "qol-clip", "Clip range is too short", 2.5)
            return nil, nil
        end
        return a, b
    end

    local bitmap_sub_codecs = {
        hdmv_pgs_subtitle = true,
        dvd_subtitle = true,
        dvb_subtitle = true,
        xsub = true,
    }

    local function escape_ff_filter_path(p)
        local s = tostring(p or ""):gsub("\\", "/")
        s = s:gsub(":", "\\:")
        s = s:gsub("'", "\\'")
        s = s:gsub("%[", "\\["):gsub("%]", "\\]")
        s = s:gsub(",", "\\,"):gsub(";", "\\;")
        return s
    end

    local function build_sub_burn_filter(src)
        if not prefs.clip_burn_subs or not mp.get_property_bool("sub-visibility", true) then
            return nil, nil
        end
        local tracks = mp.get_property_native("track-list") or {}
        local emb_idx = 0
        for _, t in ipairs(tracks) do
            if t.type == "sub" then
                if t.selected then
                    local codec = tostring(t.codec or ""):lower()
                    if bitmap_sub_codecs[codec] then
                        return nil, "bitmap"
                    end
                    if t.external and t["external-filename"] then
                        local ext_p = t["external-filename"]
                        if not ext_p:match("^[%a%+%-%.]+://") then
                            local norm = normalize_path(ext_p)
                            if norm and utils.file_info(norm) then
                                return "subtitles='" .. escape_ff_filter_path(norm) .. "'", "external"
                            end
                        end
                        return nil, nil
                    end
                    return "subtitles='" .. escape_ff_filter_path(src) .. "':si=" .. tostring(emb_idx), "embedded"
                end
                if not t.external then
                    emb_idx = emb_idx + 1
                end
            end
        end
        return nil, nil
    end

    local function export_clip(kind)
        if mp.get_property_bool("idle-active", true) then return end
        local raw_path = mp.get_property("path") or ""
        if raw_path == "" or raw_path:match("^[%a%+%-%.]+://") then
            toast("warn", "qol-clip", "Clip export currently works on local video files", 3.0)
            return
        end
        local a, b = get_ab_range()
        if not a then return end

        local src = normalize_path(raw_path)
        local rel = compute_media_rel_folder()
        local target_dir = utils.join_path(clips_base_dir, rel)
        if not ensure_dir(target_dir) then
            ensure_dir(clips_base_dir)
            target_dir = clips_base_dir
            rel = ""
        end

        local base = sanitize(clean_title(mp.get_property("filename") or "clip"))
        local stamp = fmt_time(a):gsub(":", "_") .. "-" .. fmt_time(b):gsub(":", "_")
        local ext = (kind == "gif") and ".gif" or ".mp4"
        local out_file = utils.join_path(target_dir, string.format("%s [%s]%s", base, stamp, ext))
        local duration = string.format("%.3f", b - a)
        local start_s = string.format("%.3f", a)

        local sub_vf, sub_kind = build_sub_burn_filter(src)
        local sub_offset = string.format("%.3f", a - (mp.get_property_number("sub-delay", 0) or 0))
        local burn_prefix = sub_vf and ("setpts=PTS+(" .. sub_offset .. ")/TB," .. sub_vf .. ",setpts=PTS-STARTPTS") or nil
        local is_lossless = (kind == "mp4" and not burn_prefix)
        local args
        if kind == "gif" then
            if (b - a) > 20 then
                toast("warn", "qol-clip", "GIFs should be 20s or shorter (use MP4 for longer clips)", 3.5)
                return
            end
            local gif_vf = "fps=15,scale=640:-1:flags=lanczos,split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse"
            args = {
                "ffmpeg", "-y", "-nostdin", "-ss", start_s, "-t", duration, "-i", src,
                "-vf", burn_prefix and (burn_prefix .. "," .. gif_vf) or gif_vf,
                "-loop", "0", out_file,
            }
        elseif is_lossless then
            -- Fast lossless stream-copy (<1s, zero quality loss) when Burn Subtitles is OFF
            args = {
                "ffmpeg", "-y", "-nostdin", "-ss", start_s, "-i", src, "-t", duration,
                "-map", "0:v:0", "-map", "0:a?", "-c", "copy",
                "-avoid_negative_ts", "make_zero", "-movflags", "+faststart", out_file,
            }
        else
            args = { "ffmpeg", "-y", "-nostdin", "-ss", start_s, "-t", duration, "-i", src, "-vf", burn_prefix }
            for _, a_opt in ipairs({
                "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out_file,
            }) do
                args[#args + 1] = a_opt
            end
        end

        local sub_note = sub_vf and " + subs" or (is_lossless and ", lossless" or (sub_kind == "bitmap" and " (bitmap subs skipped)" or ""))
        toast("info", "qol-clip", "Exporting " .. kind:upper() .. " clip (" .. fmt_time(b - a) .. sub_note .. ")...", 6.0)
        mp.command_native_async({
            name = "subprocess",
            playback_only = false,
            capture_stdout = true,
            capture_stderr = true,
            args = args,
        }, function(ok, res)
            if ok and res and res.status == 0 then
                local label = rel ~= "" and ("mpv Clips" .. path_sep .. (is_windows and rel:gsub("/", "\\") or rel)) or "mpv Clips"
                local saved_msg = is_lossless
                    and ("Clip saved (lossless): " .. short_text(label, 42))
                    or (kind:upper() .. " clip saved to " .. short_text(label, 46))
                toast("success", "qol-clip", saved_msg, 3.5)
            elseif not ok or (res and res.error_string == "init") then
                local hint = is_windows
                    and "FFmpeg not found — install via: winget install Gyan.FFmpeg"
                    or "FFmpeg not found — install ffmpeg via your package manager"
                toast("warn", "qol-clip", hint, 4.5)
            else
                toast("error", "qol-clip", "Clip export failed (make sure FFmpeg is in PATH)", 3.5)
            end
        end)
    end

    mp.add_key_binding(nil, "clip-set-a", function()
        local pos = mp.get_property_number("time-pos")
        if not pos then return end
        mp.set_property_number("ab-loop-a", pos)
        toast("info", "qol-clip", "Clip Start (A) set at " .. fmt_time(pos), 2.0)
    end)

    mp.add_key_binding(nil, "clip-set-b", function()
        local pos = mp.get_property_number("time-pos")
        if not pos then return end
        mp.set_property_number("ab-loop-b", pos)
        toast("info", "qol-clip", "Clip End (B) set at " .. fmt_time(pos), 2.0)
    end)

    mp.add_key_binding(nil, "clip-clear-ab", function()
        mp.set_property("ab-loop-a", "no")
        mp.set_property("ab-loop-b", "no")
        toast("info", "qol-clip", "A-B Loop cleared", 1.8)
    end)

    mp.add_key_binding(nil, "toggle-clip-burn-subs", function()
        prefs.clip_burn_subs = not prefs.clip_burn_subs
        save_prefs()
        mp.set_property_bool("user-data/qol/clip-burn-subs", prefs.clip_burn_subs)
        toast(prefs.clip_burn_subs and "success" or "info", "qol-clip",
            "Burn Subtitles in Clips: " .. (prefs.clip_burn_subs and "ON" or "OFF"), 2.2)
    end)
    mp.add_key_binding(nil, "export-mp4", function() export_clip("mp4") end)
    mp.add_key_binding(nil, "export-gif", function() export_clip("gif") end)
    mp.add_key_binding(nil, "open-clips", function()
        open_folder_in_fm(clips_base_dir)
    end)
end

-- =============================================================================
-- 10. Scene Bookmarks (bookmarks.json + searchable jump picker)
-- =============================================================================
do
    local bm_path = mp.command_native({ "expand-path", "~~/bookmarks.json" })
    local bookmarks = read_json_file(bm_path) or {}

    local function current_key()
        return normalize_path(mp.get_property("path") or "")
    end

    mp.add_key_binding(nil, "bookmark-add", function()
        local key = current_key()
        local pos = mp.get_property_number("time-pos")
        if not key or not pos then return end
        local list = bookmarks[key] or {}
        local ch = mp.get_property("chapter-metadata/title") or ""
        local label = ch ~= "" and ch or ("Scene at " .. fmt_time(pos))
        list[#list + 1] = { time = pos, label = label }
        table.sort(list, function(a, b) return a.time < b.time end)
        bookmarks[key] = list
        write_json_file(bm_path, bookmarks)
        local toast_lbl = ch ~= "" and (ch .. " (" .. fmt_time(pos) .. ")") or label
        toast("success", "qol-bm", "Bookmark saved: " .. toast_lbl, 2.4)
    end)

    mp.add_key_binding(nil, "bookmark-list", function()
        local key = current_key()
        local list = key and bookmarks[key] or nil
        if not list or #list == 0 then
            toast("warn", "qol-bm", "No bookmarks for this video yet (press 'b' to save one)", 2.5)
            return
        end
        if mx_picker_ready() and open_mx_picker({ mode = "bookmarks", items = list }) then
            return
        end
        local items = {}
        for _, bm in ipairs(list) do
            local lbl = tostring(bm.label or "")
            if not lbl:match("^%d+:%d%d") then
                lbl = fmt_time(bm.time or 0) .. " — " .. lbl
            end
            items[#items + 1] = lbl
        end
        mp_input.select({
            prompt = "Jump to Bookmark:",
            items = items,
            submit = function(idx)
                local chosen = list[idx]
                if chosen then
                    mp.commandv("seek", chosen.time, "absolute", "exact")
                    toast("info", "qol-bm", "Jumped to " .. chosen.label, 2.0)
                end
            end,
        })
    end)

    mp.register_script_message("bookmark-jump-time", function(t_str)
        local t = tonumber(t_str)
        if not t then return end
        mp.commandv("seek", t, "absolute", "exact")
        toast("info", "qol-bm", "Jumped to " .. fmt_time(t), 2.0)
    end)

    mp.register_script_message("bookmark-delete-time", function(t_str)
        local t = tonumber(t_str)
        local key = current_key()
        local list = key and bookmarks[key] or nil
        if not t or not list then return end
        for i, bm in ipairs(list) do
            if math.abs((bm.time or 0) - t) < 0.05 then
                table.remove(list, i)
                break
            end
        end
        if #list == 0 then bookmarks[key] = nil end
        write_json_file(bm_path, bookmarks)
    end)

    mp.add_key_binding(nil, "bookmark-clear", function()
        local key = current_key()
        if not key or not bookmarks[key] or #bookmarks[key] == 0 then
            toast("info", "qol-bm", "No bookmarks to clear", 1.8)
            return
        end
        bookmarks[key] = nil
        write_json_file(bm_path, bookmarks)
        toast("info", "qol-bm", "Cleared bookmarks for this video", 2.0)
    end)
end

-- =============================================================================
-- 11. On-Demand Update Checker & Updater (mpv + mpv-notty releases)
-- =============================================================================
do
    local checking_update = false

    local function parse_semver(tag)
        if not tag then return nil end
        local a, b, c = tostring(tag):match("v?(%d+)%.(%d+)%.(%d+)")
        if not a then return nil end
        return tonumber(a), tonumber(b), tonumber(c)
    end

    local function is_newer_semver(remote_tag, local_tag)
        local r1, r2, r3 = parse_semver(remote_tag)
        local l1, l2, l3 = parse_semver(local_tag)
        if not r1 or not l1 then return false end
        if r1 ~= l1 then return r1 > l1 end
        if r2 ~= l2 then return r2 > l2 end
        return r3 > l3
    end

    mp.add_key_binding(nil, "check-updates", function()
        if checking_update then return end
        checking_update = true

        if not is_windows then
            toast("info", "qol-update", "Checking for mpv-notty updates...", 5.0)
            mp.command_native_async({
                name = "subprocess",
                playback_only = false,
                capture_stdout = true,
                capture_stderr = true,
                args = {
                    curl_exe, "-sL", "--max-time", "10",
                    "-H", "User-Agent: mpv-notty-linux",
                    "https://api.github.com/repos/" .. NOTTY_REPO .. "/releases/latest",
                },
            }, function(success, res)
                checking_update = false
                if not success or not res or res.status ~= 0 or not res.stdout or res.stdout == "" then
                    toast("warn", "qol-update", "Could not check for updates (offline?)", 3.5)
                    return
                end
                local data = utils.parse_json(res.stdout)
                if type(data) ~= "table" or not data.tag_name then
                    toast("warn", "qol-update", "Unexpected GitHub API response", 3.5)
                    return
                end
                local remote_tag = tostring(data.tag_name)
                local local_mpv = (mp.get_property("mpv-version") or "mpv"):gsub("^mpv%s+", "")
                if is_newer_semver(remote_tag, NOTTY_VERSION) then
                    toast("warn", "qol-update",
                        "mpv-notty " .. remote_tag .. " available (local v" .. NOTTY_VERSION .. ", mpv " .. local_mpv .. ")", 5.5)
                else
                    toast("success", "qol-update",
                        "Up to date! (mpv " .. local_mpv .. " • mpv-notty v" .. NOTTY_VERSION .. ")", 4.0)
                end
            end)
            return
        end

        toast("info", "qol-update", "Checking for mpv & mpv-notty updates...", 5.0)

        local done = 0
        local mpv_state = { ok = false, up_to_date = true, tag = "" }
        local notty_state = { ok = false, up_to_date = true, tag = "v" .. NOTTY_VERSION }

        local function finish_if_ready()
            done = done + 1
            if done < 2 then return end
            checking_update = false

            if not mpv_state.ok and not notty_state.ok then
                toast("warn", "qol-update", "Could not check for updates (offline?)", 3.5)
                return
            end

            local updates = {}
            if mpv_state.ok and not mpv_state.up_to_date then
                updates[#updates + 1] = "mpv (" .. mpv_state.tag .. ")"
            end
            if notty_state.ok and not notty_state.up_to_date then
                updates[#updates + 1] = "mpv-notty (" .. notty_state.tag .. ")"
            end

            if #updates > 0 then
                toast("warn", "qol-update",
                    "Update available: " .. table.concat(updates, " & ") .. " — use System > Update mpv & Config", 5.5)
            else
                local parts = {}
                if mpv_state.ok then parts[#parts + 1] = "mpv " .. mpv_state.tag end
                parts[#parts + 1] = "mpv-notty v" .. NOTTY_VERSION
                toast("success", "qol-update", "Up to date! (" .. table.concat(parts, " • ") .. ")", 4.0)
            end
        end

        -- 1. Check shinchiro mpv build
        mp.command_native_async({
            name = "subprocess",
            playback_only = false,
            capture_stdout = true,
            capture_stderr = true,
            args = {
                curl_exe, "-sL", "--max-time", "10",
                "-H", "User-Agent: mpv-notty-updater",
                "https://api.github.com/repos/shinchiro/mpv-winbuild-cmake/releases/latest",
            },
        }, function(success, res)
            if success and res and res.status == 0 and res.stdout and res.stdout ~= "" then
                local data = utils.parse_json(res.stdout)
                if type(data) == "table" and data.tag_name then
                    mpv_state.ok = true
                    mpv_state.tag = tostring(data.tag_name)
                    local remote_hash = nil
                    if type(data.assets) == "table" then
                        for _, a in ipairs(data.assets) do
                            if type(a.name) == "string" and a.name:match("^mpv%-x86_64%-v3%-") then
                                remote_hash = a.name:match("git%-([0-9a-f]+)")
                                break
                            end
                        end
                    end
                    local local_ver = mp.get_property("mpv-version") or ""
                    local local_hash = local_ver:match("%-g([0-9a-f]+)")
                    local is_same = false
                    if remote_hash and local_hash then
                        local n = math.min(#remote_hash, #local_hash)
                        if n >= 7 and remote_hash:sub(1, n):lower() == local_hash:sub(1, n):lower() then
                            is_same = true
                        end
                    end
                    mpv_state.up_to_date = is_same
                end
            end
            finish_if_ready()
        end)

        -- 2. Check mpv-notty GitHub release
        mp.command_native_async({
            name = "subprocess",
            playback_only = false,
            capture_stdout = true,
            capture_stderr = true,
            args = {
                curl_exe, "-sL", "--max-time", "10",
                "-H", "User-Agent: mpv-notty-updater",
                "https://api.github.com/repos/" .. NOTTY_REPO .. "/releases/latest",
            },
        }, function(success, res)
            if success and res and res.status == 0 and res.stdout and res.stdout ~= "" then
                local data = utils.parse_json(res.stdout)
                if type(data) == "table" and data.tag_name then
                    notty_state.ok = true
                    notty_state.tag = tostring(data.tag_name)
                    notty_state.up_to_date = not is_newer_semver(data.tag_name, NOTTY_VERSION)
                end
            end
            finish_if_ready()
        end)
    end)

    mp.add_key_binding(nil, "run-updater", function()
        if not is_windows then
            toast("info", "qol-update", "Update mpv via your package manager (pacman/apt/dnf) & re-run installer/install.sh for mpv-notty", 5.0)
            return
        end
        local portable_path = native_path(mp.command_native({ "expand-path", "~~/../installer/update-mpv.ps1" }))
        local localappdata = native_path(os.getenv("LOCALAPPDATA") or "")
        local installed_path = native_path(utils.join_path(localappdata, "Programs\\mpv\\installer\\update-mpv.ps1"))
        local script_path = utils.file_info(portable_path) and portable_path or installed_path
        if not utils.file_info(script_path) then
            toast("error", "qol-update", "Updater script not found", 3.0)
            return
        end
        toast("info", "qol-update", "Launching mpv-notty updater...", 2.0)
        mp.command_native_async({
            name = "subprocess",
            playback_only = false,
            detach = true,
            args = {
                "cmd.exe", "/c", "start", "mpv-notty Updater",
                "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script_path,
            },
        })
        mp.add_timeout(0.3, function()
            mp.commandv("quit-watch-later")
        end)
    end)
end

-- =============================================================================
-- 12. Clean On-Screen Movie / Anime Titles (strips scene/torrent tags)
-- =============================================================================
local function strip_streaming_junk(s)
    if not s or s == "" then return s end
    local lower = s:lower()
    -- Strip common streaming-site prefixes (word-bounded so "Watchmen" / "Free Guy" stay intact)
    local prefixes = {
        "watch free ", "watch online ", "watch full ", "watch ",
        "stream free ", "stream online ", "stream ",
        "download free ", "download ",
        "free watch ", "free online ", "free download ",
        "full movie online ", "full movies online ", "full movie ", "full movies ",
    }
    local changed = true
    while changed do
        changed = false
        lower = s:lower()
        for _, p in ipairs(prefixes) do
            if lower:sub(1, #p) == p and #s > #p + 1 then
                s = s:sub(#p + 1):gsub("^[%s:–—%-]+", "")
                changed = true
                break
            end
        end
    end

    -- Cut trailing streaming-site spam phrases
    lower = s:lower()
    local cut = nil
    for _, tok in ipairs({
        " full movies", " full movie", " movies online", " movie online",
        " watch online", " watch free", " online free", " free online",
        " free hd", " full hd", " hd online", " online hd",
        " free streaming", " stream online", " free download",
        " english sub", " eng sub", " hindi dubbed", " dual audio",
    }) do
        local pos = lower:find(tok, 1, true)
        if pos and (not cut or pos < cut) then cut = pos end
    end
    if cut and cut > 2 then
        s = s:sub(1, cut - 1)
    end

    -- Trim trailing standalone streaming/rip tags
    local tail_tags = {
        " online", " hd", " fhd", " uhd", " cam", " hdcam", " hdts",
        " telesync", " dvdrip", " dvdscr", " screener",
    }
    changed = true
    while changed do
        changed = false
        s = s:gsub("[%s%-–—]+$", "")
        lower = s:lower()
        for _, t in ipairs(tail_tags) do
            if #s > #t + 1 and lower:sub(-#t) == t then
                s = s:sub(1, #s - #t)
                changed = true
                break
            end
        end
    end
    return s:gsub("%s+", " "):gsub("^%s+", ""):gsub("[%s%-–—]+$", "")
end

local function format_pretty_title(filename)
    if not filename or filename == "" then return nil end
    local s = filename:gsub("%.[^%.]+$", "")
    -- Strip bracketed release tags like [SubsPlease] or [YTS.MX]
    s = s:gsub("%b[]", " ")
    -- Replace dots/underscores with spaces
    s = s:gsub("[_%.]+", " ")
    s = s:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    s = strip_streaming_junk(s)

    -- TV/Anime S01E04 pattern
    local before, sn, ep = s:match("^(.-)%s+[Ss](%d%d?)[%s%-]*[Ee](%d%d%d?)%f[%W]")
    if before and before ~= "" then
        before = before:gsub("[%(%s%-]+$", "")
        return string.format("%s — S%02dE%02d", before, tonumber(sn), tonumber(ep))
    end

    -- Anime "Title - 04" pattern
    local abefore, aep = s:match("^(.-)%s+%-%s+(%d%d%d?)%f[%W]")
    if abefore and abefore ~= "" and tonumber(aep) and tonumber(aep) < 1900 then
        abefore = abefore:gsub("[%(%s%-]+$", "")
        return string.format("%s — Ep %02d", abefore, tonumber(aep))
    end

    -- Movie "Title (2008)" or "Title 2008 1080p..."
    -- Pick the last plausible release year (1920..2035) before any quality/codec token
    -- that leaves a non-empty title prefix (fixes "Blade Runner 2049 2017", "1917 2019",
    -- "2001 A Space Odyssey 1968").
    local lower_q = s:lower()
    local q_cut = #s + 1
    for _, tok in ipairs({
        " 2160p", " 1080p", " 720p", " 480p", " bluray", " bdrip", " brrip",
        " webrip", " web-dl", " webdl", " hdtv", " remux", " x264", " x265", " hevc", " 10bit"
    }) do
        local pos = lower_q:find(tok, 1, true)
        if pos and pos < q_cut then q_cut = pos end
    end
    local search_head = s:sub(1, q_cut - 1) .. " "
    local best_before, best_yr = nil, nil
    local scan_pos = 1
    while true do
        local m_start, _, y_str = search_head:find("%s+%(?([12][09]%d%d)%)?%s", scan_pos)
        if not m_start then break end
        local y_num = tonumber(y_str)
        local prefix = search_head:sub(1, m_start - 1):gsub("[%(%s%-]+$", "")
        if y_num and y_num >= 1920 and y_num <= 2035 and #prefix >= 2 then
            best_before, best_yr = prefix, y_str
        end
        scan_pos = m_start + 1
    end
    if best_before and best_yr then
        return string.format("%s (%s)", best_before, best_yr)
    end

    -- Strip trailing quality/codec tags if no year/episode matched
    local lower = s:lower()
    local cut = nil
    for _, tok in ipairs({
        " 2160p", " 1080p", " 720p", " 480p", " bluray", " bdrip", " brrip",
        " webrip", " web-dl", " webdl", " hdtv", " remux", " x264", " x265", " hevc", " 10bit"
    }) do
        local pos = lower:find(tok, 1, true)
        if pos and (not cut or pos < cut) then cut = pos end
    end
    if cut and cut > 2 then
        s = s:sub(1, cut - 1)
    end
    s = s:gsub("%b()", " "):gsub("%s+", " "):gsub("[%s%-]+$", ""):gsub("^%s+", "")
    return s ~= "" and s or nil
end

do
    local function apply_clean_title()
        local path = mp.get_property("path") or ""
        if path == "" or path:match("^[%a%+%-%.]+://") then return end
        local filename = mp.get_property("filename") or ""
        local media_title = mp.get_property("media-title") or ""
        -- Only format if media-title is the raw filename or has scene/release tags
        local stem = filename:gsub("%.[^%.]+$", "")
        if media_title == filename or media_title == stem or media_title:find("1080p", 1, true) or media_title:find("720p", 1, true) or media_title:find("2160p", 1, true) or media_title:find("BluRay", 1, true) or media_title:find("WEBRip", 1, true) then
            local pretty = format_pretty_title(filename)
            if pretty then
                mp.set_property("file-local-options/force-media-title", pretty)
            end
        end
    end

    -- Clear any stale force-media-title before next playlist item loads, then apply per-file
    -- inside on_preloaded so both the UI and watch_history.jsonl get the clean title!
    mp.register_event("start-file", function()
        mp.set_property("force-media-title", "")
    end)
    mp.add_hook("on_preloaded", 50, apply_clean_title)

    -- Lightweight progress history (powers ModernX Recently Watched timestamps)
    local prog_path = mp.command_native({ "expand-path", "~~/progress_history.json" })
    local prog_hist = read_json_file(prog_path) or {}
    local active_prog_key, active_prog_title, active_prog_pos, active_prog_dur = nil, nil, 0, 0

    local function save_progress_snapshot()
        if not active_prog_key or active_prog_key == "" then return end
        local pos = mp.get_property_number("time-pos", active_prog_pos) or active_prog_pos or 0
        local dur = mp.get_property_number("duration", active_prog_dur) or active_prog_dur or 0
        local title = mp.get_property("media-title") or active_prog_title or active_prog_key
        prog_hist[active_prog_key] = {
            title = title,
            pos = math.floor(pos + 0.5),
            dur = math.floor(dur + 0.5),
            ts = os.time(),
        }
        local keys = {}
        for k, v in pairs(prog_hist) do
            if type(v) == "table" then keys[#keys + 1] = { k = k, ts = tonumber(v.ts) or 0 }
            else prog_hist[k] = nil end
        end
        if #keys > 40 then
            table.sort(keys, function(a, b) return a.ts > b.ts end)
            for i = 41, #keys do prog_hist[keys[i].k] = nil end
        end
        write_json_file(prog_path, prog_hist)
    end

    mp.register_event("file-loaded", function()
        local raw = mp.get_property("path") or ""
        if raw == "" then return end
        active_prog_key = normalize_path(raw) or raw
        active_prog_title = mp.get_property("media-title") or mp.get_property("filename") or raw
        active_prog_dur = mp.get_property_number("duration", 0) or 0
        active_prog_pos = mp.get_property_number("time-pos", 0) or 0
        save_progress_snapshot()
    end)
    register_time_pos_listener(function(v) if v >= 0 then active_prog_pos = v end end)
    mp.observe_property("duration", "number", function(_, v) if v and v > 0 then active_prog_dur = v end end)
    mp.observe_property("pause", "bool", function(_, paused) if paused and active_prog_key then save_progress_snapshot() end end)
    mp.register_event("end-file", save_progress_snapshot)
    mp.register_event("shutdown", save_progress_snapshot)
end

-- =============================================================================
-- 13. Folder-Wise Media Browser (Browse subfolders & pick files cleanly)
-- =============================================================================
do
    local video_exts = {
        mkv = true, mp4 = true, m4v = true, webm = true, avi = true, mov = true,
        wmv = true, flv = true, ts = true, m2ts = true, mts = true, mpg = true,
        mpeg = true, ogv = true, rmvb = true, vob = true, ["3gp"] = true,
    }

    local function parent_dir(dir)
        local clean = dir:gsub("[\\/]+$", "")
        if clean == "" then return nil end
        if is_windows then
            local p = clean:match("^(.*)[\\/][^\\/]+$")
            if p and p:match("^%a:$") then p = p .. "\\" end
            return p
        end
        local p = clean:match("^(.*)/[^/]+$")
        if p == "" then return "/" end
        return p
    end

    local function browse_dir(dir)
        local dirs = utils.readdir(dir, "dirs") or {}
        local files = utils.readdir(dir, "files") or {}
        table.sort(dirs, function(a, b) return a:lower() < b:lower() end)
        table.sort(files, function(a, b) return a:lower() < b:lower() end)

        local cur_path = normalize_path(mp.get_property("path") or "") or ""
        local entries = {}
        local labels = {}

        local up = parent_dir(dir)
        if up and up ~= dir then
            entries[#entries + 1] = { kind = "dir", path = up }
            labels[#labels + 1] = "⬆  ..  (Parent Folder)"
        end

        for _, d in ipairs(dirs) do
            if d:sub(1, 1) ~= "." then
                entries[#entries + 1] = { kind = "dir", path = native_path(utils.join_path(dir, d)) }
                labels[#labels + 1] = "📁  " .. d .. "/"
            end
        end

        for _, f in ipairs(files) do
            local ext = (f:match("%.([^%.]+)$") or ""):lower()
            if video_exts[ext] then
                local full = native_path(utils.join_path(dir, f))
                local is_cur = (path_key(full) == path_key(cur_path))
                local pretty = format_pretty_title(f) or f
                entries[#entries + 1] = { kind = "file", path = full }
                labels[#labels + 1] = (is_cur and "▶  " or "🎬  ") .. pretty .. "   [" .. ext:upper() .. "]"
            end
        end

        if #entries == 0 then
            toast("warn", "qol-browse", "No videos or subfolders in " .. short_text(dir, 40), 2.5)
            return
        end

        local short_dir = (dir == "/") and "/" or (dir:match("([^\\/]+)$") or dir)
        if mx_picker_ready() then
            local modal_entries = {}
            for i, e in ipairs(entries) do
                local ext = e.kind == "file" and ((e.path:match("%.([^%.]+)$") or ""):upper()) or nil
                local clean_lbl = labels[i]:gsub("^⬆%s+", "↑  "):gsub("^📁%s+", ""):gsub("^▶%s+", ""):gsub("^🎬%s+", ""):gsub("%s+%[[%w]+%]$", "")
                modal_entries[#modal_entries + 1] = {
                    kind = e.kind,
                    path = e.path,
                    label = clean_lbl,
                    ext = ext,
                    current = (e.kind == "file" and path_key(e.path) == path_key(cur_path)),
                }
            end
            if open_mx_picker({
                mode = "browse",
                title = "Folder: " .. short_dir,
                dir = dir,
                entries = modal_entries,
            }) then return end
        end

        mp_input.select({
            prompt = "Folder: " .. short_dir .. "  ",
            items = labels,
            submit = function(idx)
                local chosen = entries[idx]
                if not chosen then return end
                if chosen.kind == "dir" then
                    mp.add_timeout(0.05, function() browse_dir(chosen.path) end)
                else
                    mp.commandv("loadfile", chosen.path, "replace")
                end
            end,
        })
    end

    mp.register_script_message("browse-open", function(kind, path)
        if not path or path == "" then return end
        if kind == "dir" then
            mp.add_timeout(0.03, function() browse_dir(path) end)
        else
            mp.commandv("loadfile", path, "replace")
        end
    end)

    mp.add_key_binding(nil, "browse-folder", function()
        browse_dir(get_start_dir())
    end)
end

-- =============================================================================
-- 14. Keyless Online Subtitle Auto-Finder & Interactive Search (sub_helper.py)
-- =============================================================================
do
    local helper_path = native_path(mp.command_native({ "expand-path", "~~/tools/sub_helper.py" }))
    local python_exe = is_windows and "python" or "python3"
    local searching = false
    local auto_checked_paths = {}
    local auto_checked_count = 0

    local function has_any_subtitle()
        local tracks = mp.get_property_native("track-list") or {}
        for _, t in ipairs(tracks) do
            if t.type == "sub" then return true end
        end
        return false
    end

    local function run_sub_helper(args, callback, playback_only)
        if not utils.file_info(helper_path) then
            toast("error", "qol-subdl", "Subtitle helper missing", 3.0)
            return
        end
        local cmd = { python_exe, helper_path }
        for _, a in ipairs(args) do cmd[#cmd + 1] = a end
        mp.command_native_async({
            name = "subprocess",
            playback_only = playback_only == true,
            capture_stdout = true,
            capture_stderr = true,
            args = cmd,
        }, function(ok, res)
            if not ok or (res and res.error_string == "init") then
                local hint = is_windows
                    and "Python 3 not found in PATH — install Python for online subtitles"
                    or "Python 3 not found — install python3 via your package manager"
                callback(nil, hint)
                return
            end
            if not res or not res.stdout or res.stdout == "" then
                callback(nil, "Subtitle lookup failed (offline?)")
                return
            end
            local parsed = utils.parse_json(res.stdout)
            if type(parsed) ~= "table" then
                callback(nil, "Unexpected response from subtitle helper")
                return
            end
            if not parsed.ok then
                callback(parsed, parsed.error or "No subtitles found")
                return
            end
            callback(parsed, nil)
        end)
    end

    local search_lang_override = nil

    local function get_preferred_sub_langs()
        if search_lang_override and search_lang_override ~= "" then
            return search_lang_override
        end
        local slang = mp.get_property_native("slang")
        if type(slang) == "table" and #slang > 0 then
            return table.concat(slang, ",")
        end
        return "eng"
    end

    local search_subtitles_interactive

    local function prompt_custom_sub_search(default_query, prompt_label)
        mp_input.get({
            prompt = prompt_label or "Search subtitles for: ",
            default_text = default_query or "",
            submit = function(text)
                mp_input.terminate()
                local q = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
                if q ~= "" then
                    search_subtitles_interactive(q)
                end
            end,
        })
    end

    local function prompt_sub_language(current_query)
        mp_input.get({
            prompt = "Subtitle language (e.g. eng, spa, hin, jpn — blank for default): ",
            default_text = search_lang_override or "",
            submit = function(text)
                mp_input.terminate()
                local lang = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
                if lang == "" then
                    search_lang_override = nil
                    toast("info", "qol-subdl", "Subtitle search language: Default (" .. get_preferred_sub_langs() .. ")", 2.4)
                else
                    search_lang_override = lang
                    toast("info", "qol-subdl", "Subtitle search language: " .. lang, 2.4)
                end
                search_subtitles_interactive(current_query)
            end,
        })
    end

    local function download_sub_index(idx_num, vid)
        if not idx_num or not vid or vid == "" then return end
        toast("info", "qol-subdl", "Downloading subtitle...", 8.0, true)
        run_sub_helper({ "download", tostring(idx_num), vid }, function(dl, dl_err)
            if dl_err or not dl or not dl.path then
                toast("error", "qol-subdl", dl_err or "Download failed", 3.5, true)
                return
            end
            add_external_sub_clean(dl.path, true)
            toast("success", "qol-subdl", "Subtitle loaded: " .. short_filename(dl.name or "saved", 44), 3.2, true)
        end)
    end

    search_subtitles_interactive = function(custom_query)
        local raw = mp.get_property("path") or ""
        if raw == "" or raw:match("^[%a%+%-%.]+://") then
            toast("warn", "qol-subdl", "Subtitle search works on local video files", 2.8)
            return
        end
        if searching then return end
        local vid = normalize_path(raw)
        local langs = get_preferred_sub_langs()
        searching = true
        if custom_query and custom_query ~= "" then
            toast("info", "qol-subdl", 'Searching subtitles (' .. langs .. ') for "' .. short_text(custom_query, 28) .. '"...', 8.0, true)
        else
            toast("info", "qol-subdl", "Searching online subtitles (" .. langs .. ")...", 8.0, true)
        end

        local helper_args = { "search", vid, langs }
        if custom_query and custom_query ~= "" then
            helper_args[#helper_args + 1] = custom_query
        end

        run_sub_helper(helper_args, function(data, err)
            searching = false
            if err then
                local is_api_err = type(data) == "table" and data.api_error
                toast(is_api_err and "error" or "warn", "qol-subdl", err, 3.8, true)
                return
            end
            local results = (data and type(data.results) == "table") and data.results or {}
            local q = (data and data.query and data.query ~= "") and data.query or (custom_query or "")
            local eff_lang = (data and data.lang and data.lang ~= "") and data.lang or langs
            mp.commandv("script-message-to", "modernx", "modernx-toast-clear", "qol-subdl")

            if mx_picker_ready() and open_mx_picker({
                mode = "sub_search",
                title = "Online Subtitles",
                query = q,
                lang = search_lang_override or "",
                vid = vid,
                results = results,
            }) then
                return
            end

            if #results == 0 then
                toast("warn", "qol-subdl",
                    q ~= "" and ('No ' .. langs .. ' matches for "' .. short_text(q, 28) .. '" — type title to retry')
                    or "No matching subtitles found — type title to retry", 3.5)
                prompt_custom_sub_search(q, "No match — enter movie/show title: ")
                return
            end
            local labels = {}
            for _, r in ipairs(results) do
                labels[#labels + 1] = r.label
            end
            local custom_title_idx = #labels + 1
            labels[custom_title_idx] = "Search with a different title..."
            local change_lang_idx = #labels + 1
            labels[change_lang_idx] = "Change search language (current: " .. eff_lang .. ")..."
            mp_input.select({
                prompt = (q ~= "")
                    and ('Subtitles [' .. eff_lang .. '] for "' .. short_text(q, 28) .. '":')
                    or "Select Subtitle to Download:",
                items = labels,
                submit = function(idx)
                    if idx == custom_title_idx then
                        mp.add_timeout(0.05, function()
                            prompt_custom_sub_search(q, "Search subtitles for: ")
                        end)
                        return
                    elseif idx == change_lang_idx then
                        mp.add_timeout(0.05, function()
                            prompt_sub_language(custom_query)
                        end)
                        return
                    end
                    local picked = results[idx]
                    if not picked then return end
                    download_sub_index(picked.index, vid)
                end,
            })
        end)
    end

    mp.register_script_message("sub-search-run", function(lang, query)
        if lang == "__DEFAULT__" then
            search_lang_override = nil
        elseif lang and lang ~= "" then
            search_lang_override = lang
        end
        search_subtitles_interactive((query and query ~= "") and query or nil)
    end)

    mp.register_script_message("sub-download-index", function(idx_str, vid)
        local idx_num = tonumber(idx_str)
        if idx_num and vid and vid ~= "" then
            download_sub_index(idx_num, vid)
        end
    end)

    local local_sub_exts = { srt = true, ass = true, ssa = true, vtt = true, sub = true, sup = true, idx = true }
    local local_vid_exts = {
        mkv = true, mp4 = true, m4v = true, webm = true, avi = true, mov = true,
        wmv = true, flv = true, ts = true, m2ts = true, mts = true, mpg = true,
        mpeg = true, ogv = true, rmvb = true, vob = true, ["3gp"] = true,
    }
    local lang_aliases = {
        en = { "english", "eng", "en" }, eng = { "english", "eng", "en" },
        es = { "spanish", "espanol", "castilian", "latino", "spa", "es" }, spa = { "spanish", "espanol", "castilian", "latino", "spa", "es" },
        ["es-419"] = { "latin", "latino", "spanish", "spa", "es" },
        hi = { "hindi", "hin", "hi" }, hin = { "hindi", "hin", "hi" },
        fr = { "french", "francais", "fre", "fra", "fr" }, fre = { "french", "francais", "fre", "fra", "fr" }, fra = { "french", "francais", "fre", "fra", "fr" },
        de = { "german", "deutsch", "ger", "deu", "de" }, ger = { "german", "deutsch", "ger", "deu", "de" }, deu = { "german", "deutsch", "ger", "deu", "de" },
        pt = { "portuguese", "portugues", "brazilian", "por", "pt" }, por = { "portuguese", "portugues", "brazilian", "por", "pt" },
        ["pt-br"] = { "brazilian", "portuguese", "pob", "pt-br", "pt" },
        it = { "italian", "italiano", "ita", "it" }, ita = { "italian", "italiano", "ita", "it" },
        ja = { "japanese", "jpn", "jap", "ja" }, jpn = { "japanese", "jpn", "jap", "ja" },
        ko = { "korean", "kor", "ko" }, kor = { "korean", "kor", "ko" },
        zh = { "chinese", "mandarin", "chi", "zho", "chs", "cht", "zh" }, chi = { "chinese", "mandarin", "chi", "zho", "chs", "cht", "zh" },
        ar = { "arabic", "ara", "ar" }, ara = { "arabic", "ara", "ar" },
        ru = { "russian", "rus", "ru" }, rus = { "russian", "rus", "ru" },
        tr = { "turkish", "tur", "tr" }, tur = { "turkish", "tur", "tr" },
        pl = { "polish", "pol", "pl" }, pol = { "polish", "pol", "pl" },
        nl = { "dutch", "dut", "nld", "nl" }, dut = { "dutch", "dut", "nld", "nl" },
        id = { "indonesian", "ind", "id" }, ind = { "indonesian", "ind", "id" },
        vi = { "vietnamese", "vie", "vi" }, vie = { "vietnamese", "vie", "vi" },
        th = { "thai", "tha", "th" }, tha = { "thai", "tha", "th" },
        sv = { "swedish", "swe", "sv" }, swe = { "swedish", "swe", "sv" },
        uk = { "ukrainian", "ukr", "uk" }, ukr = { "ukrainian", "ukr", "uk" },
        ro = { "romanian", "rum", "ron", "ro" }, rum = { "romanian", "rum", "ron", "ro" },
        cs = { "czech", "cze", "ces", "cs" }, cze = { "czech", "cze", "ces", "cs" },
        el = { "greek", "gre", "ell", "el" }, gre = { "greek", "gre", "ell", "el" },
        he = { "hebrew", "heb", "he" }, heb = { "hebrew", "heb", "he" },
        hu = { "hungarian", "hun", "hu" }, hun = { "hungarian", "hun", "hu" },
        fi = { "finnish", "fin", "fi" }, fin = { "finnish", "fin", "fi" },
        no = { "norwegian", "nor", "no" }, nor = { "norwegian", "nor", "no" },
        da = { "danish", "dan", "da" }, dan = { "danish", "dan", "da" },
        bn = { "bengali", "ben", "bn" }, ben = { "bengali", "ben", "bn" },
        ta = { "tamil", "tam", "ta" }, tam = { "tamil", "tam", "ta" },
        te = { "telugu", "tel", "te" }, tel = { "telugu", "tel", "te" },
        ur = { "urdu", "urd", "ur" }, urd = { "urdu", "urd", "ur" },
        fa = { "persian", "farsi", "per", "fas", "fa" }, per = { "persian", "farsi", "per", "fas", "fa" },
        ms = { "malay", "may", "msa", "ms" }, may = { "malay", "may", "msa", "ms" },
    }

    local function token_match(name_lower, tok)
        return name_lower:find("%f[%a]" .. tok .. "%f[%A]") ~= nil
    end

    local function score_local_sub(fname, fsize, slang_list)
        local lower = fname:lower()
        local ext = (lower:match("%.([^%.]+)$") or "")
        local score = 0

        -- Language preference from mpv.conf slang (highest weight)
        for rank, code in ipairs(slang_list) do
            local key = code:lower():gsub("_", "-")
            local aliases = lang_aliases[key] or lang_aliases[key:match("^([^%-]+)")] or { key }
            local matched = false
            for _, tok in ipairs(aliases) do
                if token_match(lower, tok) then
                    matched = true
                    break
                end
            end
            if matched then
                score = score + (1000 - (rank - 1) * 50)
                break
            end
        end

        -- Prefer standard full dialogue over forced / SDH / commentary / tiny stubs
        if token_match(lower, "forced") or token_match(lower, "signs") then score = score - 40 end
        if token_match(lower, "sdh") or token_match(lower, "cc") or token_match(lower, "commentary") then score = score - 15 end
        if (fsize or 0) > 0 and (fsize or 0) < 4096 then score = score - 80 end
        if ext == "ass" or ext == "srt" then score = score + 10 end
        -- Larger file gently breaks ties (full dialogue > tiny forced track)
        score = score + math.min(25, math.floor((fsize or 0) / 4096))
        return score
    end

    -- Pure Lua ZIP central-directory inspector (zero subprocess overhead, cross-platform)
    local function u16le_at(s, i)
        local b1, b2 = s:byte(i, i + 1)
        return (b1 or 0) + (b2 or 0) * 256
    end
    local function u32le_at(s, i)
        local b1, b2, b3, b4 = s:byte(i, i + 3)
        return (b1 or 0) + (b2 or 0) * 256 + (b3 or 0) * 65536 + (b4 or 0) * 16777216
    end

    local function list_zip_sub_entries(zip_path)
        local f = io.open(zip_path, "rb")
        if not f then return nil end
        local sz = f:seek("end")
        if not sz or sz < 22 then f:close(); return nil end
        local tail_len = math.min(sz, 65557)
        f:seek("set", sz - tail_len)
        local tail = f:read(tail_len) or ""
        local eocd = nil
        for i = #tail - 21, 1, -1 do
            if tail:byte(i) == 0x50 and tail:byte(i + 1) == 0x4B and tail:byte(i + 2) == 0x05 and tail:byte(i + 3) == 0x06 then
                eocd = i
                break
            end
        end
        if not eocd then f:close(); return nil end
        local cd_size = u32le_at(tail, eocd + 12)
        local cd_off = u32le_at(tail, eocd + 16)
        if cd_size <= 0 or cd_size > 2 * 1024 * 1024 or cd_off + cd_size > sz then
            f:close(); return nil
        end
        f:seek("set", cd_off)
        local cd = f:read(cd_size) or ""
        f:close()

        local entries = {}
        local pos = 1
        while pos + 45 <= #cd do
            if cd:byte(pos) ~= 0x50 or cd:byte(pos + 1) ~= 0x4B or cd:byte(pos + 2) ~= 0x01 or cd:byte(pos + 3) ~= 0x02 then
                break
            end
            local uncomp_sz = u32le_at(cd, pos + 24)
            local name_len = u16le_at(cd, pos + 28)
            local extra_len = u16le_at(cd, pos + 30)
            local cmt_len = u16le_at(cd, pos + 32)
            local name = cd:sub(pos + 46, pos + 45 + name_len)
            pos = pos + 46 + name_len + extra_len + cmt_len
            if name ~= "" and name:sub(-1) ~= "/" and not name:find("__MACOSX/", 1, true) then
                local ext = (name:match("%.([^%.]+)$") or ""):lower()
                if local_sub_exts[ext] then
                    entries[#entries + 1] = {
                        entry = name,
                        base = name:match("([^/\\]+)$") or name,
                        size = uncomp_sz,
                    }
                end
            end
        end
        return entries
    end

    local function collect_subs_in_dir(dir_path, out, seen)
        local files = utils.readdir(dir_path, "files")
        if not files then return end
        for _, f in ipairs(files) do
            local ext = (f:match("%.([^%.]+)$") or ""):lower()
            if local_sub_exts[ext] then
                local full = native_path(utils.join_path(dir_path, f))
                local key = path_key(full)
                if not seen[key] then
                    seen[key] = true
                    local info = utils.file_info(full)
                    out[#out + 1] = { path = full, name = f, size = info and info.size or 0 }
                end
            elseif ext == "zip" then
                local zfull = native_path(utils.join_path(dir_path, f))
                local ok_z, zentries = pcall(list_zip_sub_entries, zfull)
                if ok_z and type(zentries) == "table" then
                    local zurl_path = zfull:gsub("\\", "/")
                    for _, ze in ipairs(zentries) do
                        local apath = "archive://" .. zurl_path .. "|" .. ze.entry
                        local key = path_key(apath)
                        if not seen[key] then
                            seen[key] = true
                            out[#out + 1] = { path = apath, name = ze.base, size = ze.size or 0, is_archive = true }
                        end
                    end
                end
            end
        end
    end

    -- Offline local torrent-subtitle loader (runs BEFORE any online lookup):
    --   1. Always checks per-episode subfolder: <dir>/Subs/<video_stem>/ (TV/anime packs)
    --   2. Only when folder has 1 real video (dedicated movie torrent folder):
    --      checks <dir>/Subs/, <dir>/Subtitles/, <dir>/Sub/, and loose subs in <dir>/
    --   Never cross-matches unrelated movies in a shared Videos/ or Downloads/ folder.
    local function try_load_local_torrent_subs(vid)
        local dir, fname = utils.split_path(vid)
        if not dir or dir == "" or not fname or fname == "" then return false end
        dir = dir:gsub("[\\/]+$", "")
        if dir == "" and not is_windows then dir = "/" end
        local stem = fname:gsub("%.[^%.]+$", "")

        local candidates = {}
        local seen = {}

        -- 1. Check per-episode subfolder: Subs/<stem>, Subtitles/<stem>, Sub/<stem>
        local sub_dir_names = is_windows
            and { "Subs", "Subtitles", "Sub" }
            or { "Subs", "subs", "Subtitles", "subtitles", "Sub", "sub" }
        for _, sub_root in ipairs(sub_dir_names) do
            local ep_dir = native_path(utils.join_path(utils.join_path(dir, sub_root), stem))
            if utils.file_info(ep_dir) then
                collect_subs_in_dir(ep_dir, candidates, seen)
            end
        end

        -- 2. Count real (non-sample) videos in the current folder
        local root_files = utils.readdir(dir, "files") or {}
        local video_count = 0
        for _, f in ipairs(root_files) do
            local ext = (f:match("%.([^%.]+)$") or ""):lower()
            if local_vid_exts[ext] then
                local lf = f:lower()
                if not lf:find("%f[%a]sample%f[%A]") then
                    video_count = video_count + 1
                end
            end
        end

        -- Only scan shared Subs/ or loose folder subs if this is a single-movie folder
        if video_count == 1 then
            for _, sub_root in ipairs(sub_dir_names) do
                local sdir = native_path(utils.join_path(dir, sub_root))
                if utils.file_info(sdir) then
                    collect_subs_in_dir(sdir, candidates, seen)
                end
            end
            collect_subs_in_dir(dir, candidates, seen)
        end

        if #candidates == 0 then return false end

        -- Inspect currently loaded subtitles so we deduplicate paths and rescue tiny (<4 KB) forced/stub siblings
        local existing_tracks = mp.get_property_native("track-list") or {}
        local loaded_keys = {}
        local existing_sub_count = 0
        local cur_sub = nil
        for _, t in ipairs(existing_tracks) do
            if t.type == "sub" then
                existing_sub_count = existing_sub_count + 1
                if t.selected then cur_sub = t end
                if t.external and t["external-filename"] then
                    local ep = t["external-filename"]
                    if ep:match("^archive://") then
                        loaded_keys[path_key(ep)] = true
                    else
                        local norm_ep = normalize_path(ep)
                        if norm_ep then loaded_keys[path_key(norm_ep)] = true end
                    end
                end
            end
        end

        local selected_is_stub = false
        if cur_sub and cur_sub.external and cur_sub["external-filename"] then
            local ep = cur_sub["external-filename"]
            if not ep:match("^[%a%+%-%.]+://") then
                local norm_ep = normalize_path(ep)
                local finfo = norm_ep and utils.file_info(norm_ep) or nil
                if finfo and finfo.size and finfo.size < 4096 then
                    selected_is_stub = true
                end
            end
        end

        local filtered = {}
        for _, c in ipairs(candidates) do
            if not loaded_keys[path_key(c.path)] then
                filtered[#filtered + 1] = c
            end
        end
        if #filtered == 0 then return false end

        local slang_list = mp.get_property_native("slang")
        if type(slang_list) ~= "table" or #slang_list == 0 then slang_list = { "eng", "en" } end
        for _, c in ipairs(filtered) do
            c.score = score_local_sub(c.name, c.size, slang_list)
        end
        table.sort(filtered, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return a.name:lower() < b.name:lower()
        end)

        -- Auto-select best local sub when:
        --   (a) no subtitles were loaded yet, OR
        --   (b) a tiny (<4 KB) external forced/stub file is selected and Subs/ has a full (>=10 KB) track.
        -- Never override an already-selected full (>=4 KB) or embedded dialogue track.
        local need_initial_select = (existing_sub_count == 0)
        local did_select = false
        local added_any = false
        for i, c in ipairs(filtered) do
            local should_select = false
            if not did_select then
                if need_initial_select then
                    should_select = true
                elseif selected_is_stub and (c.size or 0) >= 10240 then
                    should_select = true
                end
            end
            local ok_add = pcall(mp.commandv, "sub-add", c.path, should_select and "select" or "auto")
            if ok_add then
                added_any = true
                if should_select and has_any_subtitle() then
                    did_select = true
                    mp.set_property_bool("sub-visibility", true)
                    local src_tag = c.is_archive and " (archive)" or ""
                    local prefix = selected_is_stub and "Smart Sub" or "Loaded local subtitle"
                    toast("success", "qol-subdl", prefix .. src_tag .. ": " .. short_filename(c.name, 40), 3.0)
                end
            end
            if i >= 6 then break end
        end
        return did_select or added_any
    end

    local function run_online_auto_find(vid, force_recheck)
        local cur = normalize_path(mp.get_property("path") or "")
        if not vid or cur ~= vid or has_any_subtitle() then return end
        if not force_recheck and auto_checked_paths[vid] then return end
        if auto_checked_count >= 200 then
            auto_checked_paths = {}
            auto_checked_count = 0
        end
        if not auto_checked_paths[vid] then
            auto_checked_paths[vid] = true
            auto_checked_count = auto_checked_count + 1
        end
        toast("info", "qol-subdl", "No subtitles found — searching online...", 6.0)
        run_sub_helper({ "auto", vid, get_preferred_sub_langs() }, function(dl, err)
            if normalize_path(mp.get_property("path") or "") ~= vid then return end
            if err or not dl or not dl.path then
                local is_api_err = type(dl) == "table" and dl.api_error
                if is_api_err then
                    toast("error", "qol-subdl", err or "OpenSubtitles unreachable", 4.0)
                else
                    local q = type(dl) == "table" and dl.query or nil
                    toast("warn", "qol-subdl",
                        (q and q ~= "") and ('No online subs for "' .. short_text(q, 28) .. '" (Ctrl+Shift+S)')
                        or "No online subtitles found automatically (try Ctrl+Shift+S)", 3.8)
                end
                return
            end
            add_external_sub_clean(dl.path, true)
            local tag = dl.hash_match and " (Exact Sync)" or ""
            toast("success", "qol-subdl", "Auto-loaded subtitle" .. tag .. ": " .. short_filename(dl.name or "saved", 38), 3.5)
        end, true)
    end

    -- Smart Subtitle Track Auto-Selection: rescues Signs & Songs / Forced / Commentary traps
    local smart_sub_checked = {}
    local smart_sub_checked_count = 0

    local function norm_sub_lang(lang)
        local l = tostring(lang or ""):lower():gsub("_", "-")
        local m = {
            eng = "en", jpn = "ja", spa = "es", fre = "fr", fra = "fr", ger = "de", deu = "de",
            por = "pt", pob = "pt", ita = "it", rus = "ru", kor = "ko", chi = "zh", zho = "zh",
            ara = "ar", hin = "hi", pol = "pl", dut = "nl", nld = "nl", swe = "sv",
        }
        return m[l] or m[l:match("^([^%-]+)")] or l:match("^([^%-]+)") or l
    end

    local function score_embedded_sub(t)
        local title = tostring(t.title or ""):lower()
        local codec = tostring(t.codec or ""):lower()
        local score = 0
        if t.forced then score = score - 100 end
        if token_match(title, "forced") then score = score - 100 end
        if token_match(title, "signs") or title:find("signs%s*[&/+]%s*songs") then score = score - 80 end
        if token_match(title, "songs") or token_match(title, "lyric") or token_match(title, "lyrics") or token_match(title, "karaoke") then score = score - 65 end
        if token_match(title, "commentary") or token_match(title, "trivia") or token_match(title, "notes") then score = score - 110 end
        if token_match(title, "sdh") or title:find("hearing impaired", 1, true) then score = score - 15 end
        if token_match(title, "cc") then score = score - 10 end
        if token_match(title, "full") or token_match(title, "dialogue") or token_match(title, "dialog") then score = score + 35 end
        if token_match(title, "english") or token_match(title, "default") then score = score + 12 end
        if t.default then score = score + 8 end
        if codec == "ass" or codec == "ssa" then score = score + 6 end
        return score
    end

    local function smart_select_embedded_sub(vid)
        if not vid or smart_sub_checked[vid] then return end
        if smart_sub_checked_count >= 200 then
            smart_sub_checked = {}
            smart_sub_checked_count = 0
        end
        smart_sub_checked[vid] = true
        smart_sub_checked_count = smart_sub_checked_count + 1
        -- Respect watch-later / explicit sid=no or already-restored external subs
        local sid_raw = mp.get_property("sid", "no")
        if not sid_raw or sid_raw == "no" or sid_raw == "false" or sid_raw == "" then return end
        local tracks = mp.get_property_native("track-list") or {}
        local cur_sub = nil
        for _, t in ipairs(tracks) do
            if t.type == "sub" and t.selected then
                cur_sub = t
                break
            end
        end
        if not cur_sub or cur_sub.external then return end
        local cur_score = score_embedded_sub(cur_sub)
        if cur_score >= 0 then return end

        local cur_lang = norm_sub_lang(cur_sub.lang)
        local best, best_score = cur_sub, cur_score
        for _, t in ipairs(tracks) do
            if t.type == "sub" and not t.external and t.id ~= cur_sub.id then
                local tl = norm_sub_lang(t.lang)
                if cur_lang == "" or tl == cur_lang then
                    local sc = score_embedded_sub(t)
                    if sc > best_score then
                        best, best_score = t, sc
                    end
                end
            end
        end
        if best and best.id ~= cur_sub.id and best_score >= 0 and best_score >= cur_score + 20 then
            mp.set_property_number("sid", best.id)
            local lbl = (best.title and best.title ~= "") and best.title or (best.lang or ("Track " .. tostring(best.id)))
            toast("info", "qol-sub", "Smart Sub: " .. short_text(lbl, 44), 2.5)
        end
    end

    local sub_load_timers = {}
    local function cancel_sub_load_timers()
        for i = 1, #sub_load_timers do
            sub_load_timers[i]:kill()
        end
        sub_load_timers = {}
    end
    mp.register_event("end-file", cancel_sub_load_timers)

    mp.register_event("file-loaded", function()
        cancel_sub_load_timers()
        local raw = mp.get_property("path") or ""
        if raw == "" or raw:match("^[%a%+%-%.]+://") then return end
        local vid = normalize_path(raw)
        if not vid then return end

        -- Step 0 (0.15s): Rescue embedded Signs & Songs / Forced trap tracks
        sub_load_timers[#sub_load_timers + 1] = mp.add_timeout(0.15, function()
            if normalize_path(mp.get_property("path") or "") == vid then
                smart_select_embedded_sub(vid)
            end
        end)

        -- Step 1 (0.4s): Always scan local torrent Subs/ folders & .zip archives offline
        -- (deduplicates already-loaded tracks and rescues tiny <4 KB forced/stub siblings)
        sub_load_timers[#sub_load_timers + 1] = mp.add_timeout(0.4, function()
            local cur = normalize_path(mp.get_property("path") or "")
            if cur ~= vid then return end
            try_load_local_torrent_subs(vid)
        end)

        -- Step 2 (1.2s): Only if STILL no subtitles and user opted into Auto-Find, search online
        if not prefs.auto_find_subs or auto_checked_paths[vid] then return end
        sub_load_timers[#sub_load_timers + 1] = mp.add_timeout(1.2, function()
            run_online_auto_find(vid, false)
        end)
    end)

    mp.add_key_binding(nil, "sub-auto-sync", function()
        if mp.get_property_bool("idle-active", true) then return end
        local raw = mp.get_property("path") or ""
        if raw == "" or raw:match("^[%a%+%-%.]+://") then
            toast("warn", "qol-subdl", "Auto-Sync works on local video files", 2.8)
            return
        end
        local vid = normalize_path(raw)
        local tracks = mp.get_property_native("track-list") or {}
        local ext_sub = nil
        for _, t in ipairs(tracks) do
            if t.type == "sub" and t.selected and t.external and t["external-filename"] then
                local p = t["external-filename"]
                if not p:match("^[%a%+%-%.]+://") then
                    ext_sub = normalize_path(p)
                    break
                end
            end
        end
        if not ext_sub or not utils.file_info(ext_sub) then
            toast("warn", "qol-subdl", "Auto-Sync requires an active external subtitle (.srt/.ass/.vtt)", 3.5)
            return
        end

        local stem, ext = ext_sub:match("^(.-)(%.[^%.\\/]+)$")
        if not stem then stem, ext = ext_sub, ".srt" end
        local out_sub = stem .. ".synced" .. ext
        toast("info", "qol-subdl", "Auto-syncing subtitle to audio (may take ~15s)...", 12.0)

        local function on_synced(ok, res, tool_name)
            if ok and res and res.status == 0 and utils.file_info(out_sub) then
                add_external_sub_clean(out_sub, true)
                local _, fname = utils.split_path(out_sub)
                toast("success", "qol-subdl", "Synced via " .. tool_name .. ": " .. short_filename(fname or out_sub, 36), 3.6)
                return true
            end
            return false
        end

        mp.command_native_async({
            name = "subprocess",
            playback_only = true,
            capture_stdout = true,
            capture_stderr = true,
            args = { "ffsubsync", vid, "-i", ext_sub, "-o", out_sub },
        }, function(ok, res)
            if on_synced(ok, res, "ffsubsync") then return end
            if not ok or (res and res.error_string == "init") then
                -- Fallback to alass if ffsubsync isn't installed
                mp.command_native_async({
                    name = "subprocess",
                    playback_only = true,
                    capture_stdout = true,
                    capture_stderr = true,
                    args = { "alass", vid, ext_sub, out_sub },
                }, function(aok, ares)
                    if on_synced(aok, ares, "alass") then return end
                    if not aok or (ares and ares.error_string == "init") then
                        toast("warn", "qol-subdl", "Install ffsubsync (pipx install ffsubsync) or alass for Auto-Sync", 4.5)
                    else
                        toast("error", "qol-subdl", "Subtitle auto-sync failed", 3.5)
                    end
                end)
                return
            end
            toast("error", "qol-subdl", "ffsubsync failed to align subtitle", 3.5)
        end)
    end)

    mp.add_key_binding(nil, "sub-search", function() search_subtitles_interactive() end)
    mp.add_key_binding(nil, "toggle-auto-sub", function()
        prefs.auto_find_subs = not prefs.auto_find_subs
        save_prefs()
        mp.set_property_bool("user-data/qol/auto-find-subs", prefs.auto_find_subs)
        toast(prefs.auto_find_subs and "success" or "info", "qol-subdl",
            "Auto-Find Missing Subtitles: " .. (prefs.auto_find_subs and "ON" or "OFF"), 2.4)
        -- If toggled ON while a local file with no subtitles is already open, run a search right away
        if prefs.auto_find_subs and not mp.get_property_bool("idle-active", true) and not has_any_subtitle() then
            local raw = mp.get_property("path") or ""
            if raw ~= "" and not raw:match("^[%a%+%-%.]+://") then
                local vid = normalize_path(raw)
                if vid then
                    mp.add_timeout(0.35, function()
                        if prefs.auto_find_subs and not has_any_subtitle() then
                            run_online_auto_find(vid, true)
                        end
                    end)
                end
            end
        end
    end)
end

-- =============================================================================
-- 15. Built-in Keyboard Shortcuts Cheat Sheet (F1)
-- =============================================================================
do
    local shortcuts_pairs = {
        { key = "Ctrl+K",          desc = "Command Palette (Fuzzy-Search Everything)" },
        { key = "Space",           desc = "Tap: Play / Pause   ·   Hold: 2.0× Speed" },
        { key = "f / Dbl-Click",   desc = "Toggle Fullscreen" },
        { key = "Right-Click",     desc = is_windows and "Native Windows 11 Menu" or "ModernX Menu (☰)" },
        { key = "Ctrl+O",          desc = "Open Video File" },
        { key = "Ctrl+V",          desc = "Open YouTube / Web URL from Clipboard" },
        { key = "Alt+Q",           desc = "Switch YouTube / Web Stream Quality" },
        { key = "Alt+C",           desc = "Autocrop Black Bars (Letterbox / Ultrawide)" },
        { key = "Shift+P",         desc = "Browse Folders & Pick Video" },
        { key = "h",               desc = "Recently Watched History" },
        { key = "← / →",           desc = "Seek ±5s  (hold Shift for ±30s)" },
        { key = "Ctrl+Z / Ctrl+Y", desc = "Undo / Redo Accidental Seek" },
        { key = "k",               desc = "Skip Intro / Credits (or +85s fallback)" },
        { key = "Ctrl+F",          desc = "Search Subtitle Dialogue & Jump to Quote" },
        { key = "Ctrl+Shift+S",    desc = "Search & Download Subtitles Online" },
        { key = "Ctrl+Shift+O",    desc = "Load External Subtitle File" },
        { key = "Ctrl+Shift+A",    desc = "Load External Audio Track" },
        { key = "v / z / x / Z",   desc = "Toggle Subs / Sync ±0.1s (Alt+z/x ±1s) / Reset" },
        { key = "Shift+G / F",     desc = "Bigger / Smaller Subtitles" },
        { key = "n",               desc = "Cycle Audio Presets (Downmix / Spatial / Night / Dialogue)" },
        { key = "Ctrl+1 / 2 / 0",  desc = "Anime4K Crisp / Soft / Off" },
        { key = "d",               desc = "Toggle Debanding (Fix Color Banding)" },
        { key = "b / Shift+B",     desc = "Save Scene Bookmark / Jump to Bookmark" },
        { key = "Menu / Ctrl+K",   desc = "Sleep Timer (End of File / 15-60m)" },
        { key = "s / Shift+S",     desc = "Organized Screenshot (With / Without Subs)" },
        { key = "l",               desc = "Set A-B Loop (then Capture > Export MP4 / GIF)" },
        { key = "Shift+I",         desc = "Toggle Stats Overlay" },
    }

    mp.add_key_binding(nil, "show-shortcuts", function()
        if mx_picker_ready() and open_mx_picker({ mode = "shortcuts", items = shortcuts_pairs }) then
            return
        end
        local shortcuts = {}
        for _, sc in ipairs(shortcuts_pairs) do
            shortcuts[#shortcuts + 1] = string.format("%-18s %s", sc.key, sc.desc)
        end
        mp_input.select({
            prompt = "Keyboard Shortcuts (type to filter, Esc to close):",
            items = shortcuts,
            submit = function() end,
        })
    end)
end


-- =============================================================================
-- 16. YouTube / Web Stream Quality Switcher (Alt+Q)
-- =============================================================================
do
    local default_ytdl_format = mp.get_property("ytdl-format") or "bestvideo[height<=?1440]+bestaudio/best"
    local cached_url = nil
    local cached_options = nil
    local switching_url = nil
    local fetching = false

    -- Reset ytdl-format back to default when opening a different URL (prevents format_id bleed)
    mp.register_event("start-file", function()
        local url = mp.get_property("path") or ""
        if switching_url and url == switching_url then
            switching_url = nil
        else
            switching_url = nil
            mp.set_property("ytdl-format", default_ytdl_format)
        end
    end)

    mp.register_event("file-loaded", function()
        local url = mp.get_property("path") or ""
        if url ~= cached_url then
            cached_url = nil
            cached_options = nil
        end
    end)

    local function short_codec(vcodec)
        if not vcodec or vcodec == "" or vcodec == "none" then return "" end
        local lc = vcodec:lower()
        if lc:find("^avc1") or lc:find("h264") then return "h264" end
        if lc:find("^vp0?9") then return "vp9" end
        if lc:find("^av01") then return "av1" end
        if lc:find("^hev1") or lc:find("^hvc1") then return "hevc" end
        return lc:match("^([%w]+)") or lc
    end

    local function codec_rank(codec)
        if codec == "vp9" then return 3 end
        if codec == "h264" then return 2 end
        if codec == "hevc" then return 2 end
        if codec == "av1" then return 1 end
        return 0
    end

    local function build_quality_options(info)
        local formats = type(info) == "table" and info.formats or nil
        if type(formats) ~= "table" then return nil end

        local buckets = {}
        for _, f in ipairs(formats) do
            local h = tonumber(f.height)
            local vcodec = f.vcodec or ""
            local ext = (f.ext or ""):lower()
            if h and h >= 144 and vcodec ~= "none" and ext ~= "mhtml" and f.format_id then
                local fps = tonumber(f.fps) or 30
                local hi_fps = fps >= 50
                local key = tostring(h) .. (hi_fps and "_60" or "_30")
                local codec = short_codec(vcodec)
                local tbr = tonumber(f.tbr) or tonumber(f.vbr) or 0
                local has_audio = (f.acodec and f.acodec ~= "none")
                local score = codec_rank(codec) * 100000 + tbr

                local prev = buckets[key]
                if not prev or score > prev.score then
                    buckets[key] = {
                        height = h,
                        fps = math.floor(fps + 0.5),
                        hi_fps = hi_fps,
                        codec = codec,
                        tbr = tbr,
                        format_id = tostring(f.format_id),
                        has_audio = has_audio,
                        score = score,
                    }
                end
            end
        end

        local list = {}
        for _, v in pairs(buckets) do list[#list + 1] = v end
        table.sort(list, function(a, b)
            if a.height ~= b.height then return a.height > b.height end
            return a.fps > b.fps
        end)

        local options = {
            {
                label = "Auto (Default — up to 1440p)",
                fmt = default_ytdl_format,
                height = 0,
                fps = 0,
            },
        }
        for _, v in ipairs(list) do
            local tag = v.height >= 2160 and " (4K)" or (v.height >= 1440 and " (2K)" or "")
            local fps_str = v.hi_fps and (" " .. tostring(v.fps) .. "fps") or ""
            local codec_str = v.codec ~= "" and ("  [" .. v.codec .. "]") or ""
            local br_str = v.tbr >= 1000 and string.format("  ~%.1f Mbps", v.tbr / 1000)
                or (v.tbr > 0 and string.format("  ~%d kbps", math.floor(v.tbr)) or "")
            local fmt_expr = v.has_audio and v.format_id or (v.format_id .. "+bestaudio/best")
            options[#options + 1] = {
                label = string.format("%dp%s%s%s%s", v.height, fps_str, tag, codec_str, br_str),
                fmt = fmt_expr,
                height = v.height,
                fps = v.fps,
            }
        end
        options[#options + 1] = {
            label = "Audio Only (Best Audio)",
            fmt = "bestaudio/best",
            height = -1,
            fps = 0,
        }
        return options
    end

    local function apply_quality_choice(url, chosen)
        if not url or not chosen then return end
        local pos = mp.get_property_number("time-pos", 0)
        local was_paused = mp.get_property_bool("pause", false)
        switching_url = url
        mp.set_property("ytdl-format", chosen.fmt)
        toast("info", "qol-qual", "Switching stream to " .. chosen.label .. "...", 3.5, true)
        local opts = { pause = was_paused and "yes" or "no" }
        if pos and pos > 2 then
            opts.start = string.format("%.1f", pos)
        end
        mp.command_native({ "loadfile", url, "replace", -1, opts })
    end

    local function show_quality_picker(url, options)
        local cur_h = mp.get_property_number("video-params/h", 0)
        local cur_fps = mp.get_property_number("container-fps", 0)
        local labels = {}
        local modal_opts = {}
        for _, opt in ipairs(options) do
            local is_cur = false
            if opt.height > 0 and opt.height == cur_h then
                local fps_match = (opt.fps >= 50 and cur_fps >= 50) or (opt.fps < 50 and cur_fps < 50)
                if fps_match then is_cur = true end
            end
            labels[#labels + 1] = opt.label .. (is_cur and "  ★ Current" or "")
            modal_opts[#modal_opts + 1] = { label = opt.label, current = is_cur }
        end

        if mx_picker_ready() and open_mx_picker({ mode = "quality", url = url, options = modal_opts }) then
            return
        end

        mp_input.select({
            prompt = "Stream Quality:",
            items = labels,
            submit = function(idx) apply_quality_choice(url, options[idx]) end,
        })
    end

    mp.register_script_message("quality-pick", function(idx_str)
        local idx = tonumber(idx_str)
        if idx and cached_url and cached_options and cached_options[idx] then
            apply_quality_choice(cached_url, cached_options[idx])
        end
    end)

    mp.add_key_binding(nil, "stream-quality", function()
        local url = mp.get_property("path") or ""
        if url == "" or not url:match("^https?://") then
            toast("warn", "qol-qual", "Stream Quality switcher is for YouTube & web streams", 2.8)
            return
        end
        if cached_url == url and cached_options and #cached_options > 1 then
            show_quality_picker(url, cached_options)
            return
        end
        if fetching then return end
        fetching = true
        toast("info", "qol-qual", "Fetching available stream qualities...", 8.0)

        mp.command_native_async({
            name = "subprocess",
            playback_only = true,
            capture_stdout = true,
            capture_stderr = true,
            args = { "yt-dlp", "--no-playlist", "--no-warnings", "-J", url },
        }, function(ok, res)
            fetching = false
            mp.commandv("script-message-to", "modernx", "modernx-toast-clear", "qol-qual")
            if not ok or (res and res.error_string == "init") then
                local hint = is_windows
                    and "yt-dlp not found — install via: winget install yt-dlp.yt-dlp"
                    or "yt-dlp not found — install yt-dlp via your package manager"
                toast("warn", "qol-qual", hint, 4.5)
                return
            end
            if not res or res.status ~= 0 or not res.stdout or res.stdout == "" then
                toast("warn", "qol-qual", "Could not fetch stream formats for this URL", 3.2)
                return
            end
            local parsed = utils.parse_json(res.stdout)
            local options = build_quality_options(parsed)
            if not options or #options <= 2 then
                toast("warn", "qol-qual", "No selectable video qualities found for this stream", 3.0)
                return
            end
            cached_url = url
            cached_options = options
            if (mp.get_property("path") or "") == url then
                show_quality_picker(url, options)
            end
        end)
    end)
end

-- =============================================================================
-- 17. Optional Discord Rich Presence (OFF by default, pure LuaJIT FFI: Win & Linux)
-- =============================================================================
do
    local ok_ffi, ffi = pcall(require, "ffi")
    local rpc_available = false
    local rpc_backend = nil -- "win" | "linux"
    local kernel32 = nil
    local INVALID_HANDLE = nil
    local drain_buf = nil
    local bytes_out = nil
    local bytes_avail = nil
    local linux_sa = nil

    if ok_ffi and ffi and ffi.os == "Windows" then
        pcall(ffi.cdef, "void* CreateFileA(const char*, uint32_t, uint32_t, void*, uint32_t, uint32_t, void*);")
        pcall(ffi.cdef, "int WriteFile(void*, const void*, uint32_t, uint32_t*, void*);")
        pcall(ffi.cdef, "int ReadFile(void*, void*, uint32_t, uint32_t*, void*);")
        pcall(ffi.cdef, "int PeekNamedPipe(void*, void*, uint32_t, uint32_t*, uint32_t*, uint32_t*);")
        pcall(ffi.cdef, "int CloseHandle(void*);")
        pcall(ffi.cdef, "uint32_t GetCurrentProcessId(void);")
        local ok_k32, k32 = pcall(function() return ffi.C end)
        if ok_k32 and k32 then
            kernel32 = k32
            INVALID_HANDLE = ffi.cast("void*", -1)
            drain_buf = ffi.new("uint8_t[4096]")
            bytes_out = ffi.new("uint32_t[1]")
            bytes_avail = ffi.new("uint32_t[1]")
            rpc_backend = "win"
            rpc_available = true
        end
    elseif ok_ffi and ffi and ffi.os == "Linux" then
        pcall(ffi.cdef, [[
            typedef struct { unsigned short sun_family; char sun_path[108]; } mpv_notty_sockaddr_un;
            int socket(int domain, int type, int protocol);
            int connect(int sockfd, const void *addr, unsigned int addrlen);
            intptr_t send(int sockfd, const void *buf, size_t len, int flags);
            intptr_t recv(int sockfd, void *buf, size_t len, int flags);
            int close(int fd);
            int getpid(void);
        ]])
        local ok_c, libc = pcall(function() return ffi.C end)
        if ok_c and libc then
            kernel32 = libc
            drain_buf = ffi.new("uint8_t[4096]")
            linux_sa = ffi.new("mpv_notty_sockaddr_un")
            rpc_backend = "linux"
            rpc_available = true
        end
    end

    local pipe_handle = nil -- Windows HANDLE or Linux fd (integer >= 0)
    local handshake_sent = false
    local update_timer = nil
    local keepalive_timer = nil
    local nonce_seq = 0
    local last_send_time = -10

    local function u32le(n)
        local b1 = n % 256; n = math.floor(n / 256)
        local b2 = n % 256; n = math.floor(n / 256)
        local b3 = n % 256; n = math.floor(n / 256)
        local b4 = n % 256
        return string.char(b1, b2, b3, b4)
    end

    local function rpc_close_handle()
        if not pipe_handle then return end
        if rpc_backend == "win" then
            pcall(function() kernel32.CloseHandle(pipe_handle) end)
        elseif rpc_backend == "linux" then
            pcall(function() kernel32.close(pipe_handle) end)
        end
        pipe_handle = nil
        handshake_sent = false
    end

    local function rpc_drain()
        if not pipe_handle then return end
        if rpc_backend == "win" then
            for _ = 1, 8 do
                bytes_avail[0] = 0
                local ok = kernel32.PeekNamedPipe(pipe_handle, nil, 0, nil, bytes_avail, nil)
                if ok == 0 then
                    rpc_close_handle()
                    return
                end
                if bytes_avail[0] == 0 then return end
                local to_read = math.min(tonumber(bytes_avail[0]), 4096)
                bytes_out[0] = 0
                if kernel32.ReadFile(pipe_handle, drain_buf, to_read, bytes_out, nil) == 0 then
                    rpc_close_handle()
                    return
                end
            end
        elseif rpc_backend == "linux" then
            -- MSG_DONTWAIT = 0x40; EAGAIN/EWOULDBLOCK = 11 on Linux
            for _ = 1, 8 do
                local n = tonumber(kernel32.recv(pipe_handle, drain_buf, 4096, 0x40))
                if n > 0 then
                    -- drained a chunk; loop in case more is queued
                elseif n == 0 then
                    rpc_close_handle()
                    return
                else
                    local err = ffi.errno()
                    if err ~= 11 then
                        rpc_close_handle()
                    end
                    return
                end
            end
        end
    end

    local function rpc_send_frame(opcode, payload_tbl)
        if not pipe_handle then return false end
        local json = utils.format_json(payload_tbl)
        if not json then return false end
        local frame = u32le(opcode) .. u32le(#json) .. json
        if rpc_backend == "win" then
            bytes_out[0] = 0
            local ok = kernel32.WriteFile(pipe_handle, frame, #frame, bytes_out, nil)
            if ok == 0 then
                rpc_close_handle()
                return false
            end
        elseif rpc_backend == "linux" then
            -- MSG_NOSIGNAL = 0x4000 avoids SIGPIPE on dead sockets
            local sent = tonumber(kernel32.send(pipe_handle, frame, #frame, 0x4000))
            if not sent or sent ~= #frame then
                rpc_close_handle()
                return false
            end
        end
        rpc_drain()
        return true
    end

    local function rpc_disconnect()
        if update_timer then update_timer:kill(); update_timer = nil end
        if pipe_handle then
            pcall(rpc_send_frame, 2, {})
            rpc_close_handle()
        end
        handshake_sent = false
    end

    local function linux_discord_socket_dirs()
        local dirs, seen = {}, {}
        local function add(d)
            if d and d ~= "" and not seen[d] then
                seen[d] = true
                dirs[#dirs + 1] = d
            end
        end
        local xdg = os.getenv("XDG_RUNTIME_DIR")
        if xdg and xdg ~= "" then
            add(xdg)
            add(xdg .. "/app/com.discordapp.Discord")
            add(xdg .. "/snap.discord")
            add(xdg .. "/discord")
        end
        add(os.getenv("TMPDIR"))
        add("/tmp")
        return dirs
    end

    local function rpc_connect()
        if not rpc_available then return false end
        if pipe_handle then return true end
        local cid = tostring(prefs.discord_client_id or "448016723057049601")

        if rpc_backend == "win" then
            local access = 0xC0000000 -- GENERIC_READ | GENERIC_WRITE
            for i = 0, 9 do
                local h = kernel32.CreateFileA("\\\\.\\pipe\\discord-ipc-" .. i, access, 0, nil, 3, 0, nil)
                if h ~= nil and h ~= INVALID_HANDLE then
                    pipe_handle = h
                    if rpc_send_frame(0, { v = 1, client_id = cid }) then
                        handshake_sent = true
                        return true
                    end
                end
            end
            return false
        elseif rpc_backend == "linux" then
            -- AF_UNIX = 1, SOCK_STREAM = 1
            for _, dir in ipairs(linux_discord_socket_dirs()) do
                for i = 0, 9 do
                    local spath = dir .. "/discord-ipc-" .. i
                    if #spath < 107 and utils.file_info(spath) then
                        local fd = kernel32.socket(1, 1, 0)
                        if fd >= 0 then
                            ffi.fill(linux_sa, ffi.sizeof(linux_sa), 0)
                            linux_sa.sun_family = 1
                            ffi.copy(linux_sa.sun_path, spath)
                            if kernel32.connect(fd, linux_sa, 2 + #spath + 1) == 0 then
                                pipe_handle = fd
                                if rpc_send_frame(0, { v = 1, client_id = cid }) then
                                    handshake_sent = true
                                    return true
                                end
                            else
                                kernel32.close(fd)
                            end
                        end
                    end
                end
            end
            return false
        end
        return false
    end

    local function rpc_get_pid()
        if rpc_backend == "win" then
            return tonumber(kernel32.GetCurrentProcessId()) or 1
        elseif rpc_backend == "linux" then
            return tonumber(kernel32.getpid()) or 1
        end
        return 1
    end

    local function clamp_str(s, max_len)
        s = tostring(s or "")
        if utf8_len(s) < 2 then s = s .. "  " end
        if utf8_len(s) > max_len then
            s = utf8_sub_chars(s, math.max(1, max_len - 3)) .. "..."
        end
        return s
    end

    local function rpc_push_activity()
        if not prefs.discord_rpc or not rpc_available then return end
        if not pipe_handle then
            if not rpc_connect() then return end
            -- Give Discord ~400ms to finish handshake before first SET_ACTIVITY
            if update_timer then update_timer:kill() end
            update_timer = mp.add_timeout(0.4, function()
                update_timer = nil
                rpc_push_activity()
            end)
            return
        end

        rpc_drain()
        if not pipe_handle then return end

        local idle = mp.get_property_bool("idle-active", true)
        local pid = rpc_get_pid()
        nonce_seq = nonce_seq + 1
        local nonce = "mpv-notty-" .. tostring(pid) .. "-" .. tostring(nonce_seq)

        local activity
        if idle then
            activity = {
                type = 3,
                details = "Idle",
                state = "Waiting for media",
                assets = {
                    large_image = "mpv",
                    large_text = "mpv-notty",
                    small_image = "player_stop",
                    small_text = "Idle",
                },
            }
        else
            local title = mp.get_property("media-title") or mp.get_property("filename") or "Watching video"
            local path = mp.get_property("path") or ""
            local paused = mp.get_property_bool("pause", false)
            local buffering = mp.get_property_bool("paused-for-cache", false)
            local p_pos = mp.get_property_number("playlist-pos-1", 1)
            local p_cnt = mp.get_property_number("playlist-count", 1)

            local large_img = "mpv"
            local large_txt = "mpv-notty"
            if path:match("youtube%.com/") or path:match("youtu%.be/") then
                large_img = "youtube"
                large_txt = "YouTube via mpv-notty"
            elseif path:match("^https?://") then
                large_img = "mpv_stream"
                large_txt = "Web Stream via mpv-notty"
            end

            local state_txt = buffering and "Buffering" or (paused and "Paused" or "Playing")
            local small_img = (paused or buffering) and "player_pause" or "player_play"
            if p_cnt > 1 then
                state_txt = state_txt .. string.format("  [%d/%d]", p_pos, p_cnt)
            end

            activity = {
                type = 3,
                details = clamp_str(title, 120),
                state = clamp_str(state_txt, 120),
                assets = {
                    large_image = large_img,
                    large_text = large_txt,
                    small_image = small_img,
                    small_text = state_txt,
                },
            }

            if not paused and not buffering then
                local pos = mp.get_property_number("time-pos", nil)
                local rem = mp.get_property_number("playtime-remaining", nil)
                local dur = mp.get_property_number("duration", 0)
                local now = os.time()
                if pos and rem and dur > 0 and rem > 0 then
                    activity.timestamps = {
                        start = math.floor(now - pos),
                        ["end"] = math.floor(now + rem),
                    }
                end
            end
        end

        last_send_time = mp.get_time()
        rpc_send_frame(1, {
            cmd = "SET_ACTIVITY",
            args = { pid = pid, activity = activity },
            nonce = nonce,
        })
    end

    local function schedule_rpc_update(delay_sec)
        if not prefs.discord_rpc or not rpc_available then return end
        local now = mp.get_time()
        local wait = delay_sec or 0.6
        if (now - last_send_time) < 2.0 then
            wait = math.max(wait, 2.0 - (now - last_send_time))
        end
        if update_timer then update_timer:kill() end
        update_timer = mp.add_timeout(wait, function()
            update_timer = nil
            rpc_push_activity()
        end)
    end

    local function start_keepalive()
        if keepalive_timer then keepalive_timer:kill() end
        keepalive_timer = mp.add_periodic_timer(15, function()
            if not prefs.discord_rpc then
                if keepalive_timer then keepalive_timer:kill(); keepalive_timer = nil end
                return
            end
            if not pipe_handle then
                rpc_push_activity()
            else
                rpc_drain()
            end
        end)
    end

    local function stop_keepalive()
        if keepalive_timer then keepalive_timer:kill(); keepalive_timer = nil end
    end

    if prefs.discord_rpc and rpc_available then
        start_keepalive()
        schedule_rpc_update(1.0)
    end

    mp.register_event("file-loaded", function() schedule_rpc_update(0.8) end)
    mp.register_event("seek", function() schedule_rpc_update(0.6) end)
    mp.observe_property("pause", "bool", function() schedule_rpc_update(0.4) end)
    mp.observe_property("idle-active", "bool", function() schedule_rpc_update(0.5) end)
    mp.observe_property("media-title", "string", function() schedule_rpc_update(0.8) end)
    mp.observe_property("speed", "number", function() schedule_rpc_update(0.8) end)
    mp.register_event("shutdown", function()
        stop_keepalive()
        rpc_disconnect()
    end)

    mp.add_key_binding(nil, "toggle-discord-rpc", function()
        if not rpc_available then
            toast("warn", "qol-rpc", "Discord RPC requires LuaJIT mpv (Windows or Linux)", 3.0)
            return
        end
        prefs.discord_rpc = not prefs.discord_rpc
        save_prefs()
        mp.set_property_bool("user-data/qol/discord-rpc", prefs.discord_rpc)
        if prefs.discord_rpc then
            local connected = rpc_connect()
            start_keepalive()
            if connected then
                schedule_rpc_update(0.4)
                toast("success", "qol-rpc", "Discord Rich Presence: ON (Connected)", 2.6)
            else
                toast("info", "qol-rpc", "Discord Rich Presence: ON (waiting for Discord desktop app)", 3.2)
            end
        else
            stop_keepalive()
            rpc_disconnect()
            toast("info", "qol-rpc", "Discord Rich Presence: OFF", 2.2)
        end
    end)
end

-- =============================================================================
-- 18. Searchable Subtitle Dialogue Seeker (Ctrl+F)
-- =============================================================================
do
    local dialogue_cache = {}
    local dialogue_cache_order = {}
    local MAX_CACHE_ENTRIES = 2
    local MAX_SUB_BYTES = 16 * 1024 * 1024
    local indexing = false
    local dial_seq = 0
    local active_tmp_srt = nil
    local active_extract_proc = nil
    local MAX_CUES = 4000
    local bitmap_codecs = {
        hdmv_pgs_subtitle = true, dvd_subtitle = true, dvb_subtitle = true, xsub = true,
    }

    local function cache_put(key, lines)
        if not dialogue_cache[key] then
            if #dialogue_cache_order >= MAX_CACHE_ENTRIES then
                local oldest = table.remove(dialogue_cache_order, 1)
                if oldest then dialogue_cache[oldest] = nil end
            end
            dialogue_cache_order[#dialogue_cache_order + 1] = key
        end
        dialogue_cache[key] = lines
    end

    local function cleanup_dialogue_state()
        dial_seq = dial_seq + 1
        if active_extract_proc then
            pcall(mp.abort_async_command, active_extract_proc)
            active_extract_proc = nil
        end
        if active_tmp_srt then
            os.remove(active_tmp_srt)
            active_tmp_srt = nil
        end
        indexing = false
        dialogue_cache = {}
        dialogue_cache_order = {}
    end

    qol_clear_dialogue_cache = function()
        dialogue_cache = {}
        dialogue_cache_order = {}
    end

    mp.register_event("end-file", cleanup_dialogue_state)
    mp.register_event("shutdown", cleanup_dialogue_state)

    local function clean_sub_text(s)
        if not s then return "" end
        -- Skip ASS vector drawing commands like {\p1}m 0 0 ...
        if s:find("\\p[1-9]") then return "" end
        s = s:gsub("{[^}]*}", "")
        s = s:gsub("<[^>]+>", "")
        s = s:gsub("\\[Nn]", " "):gsub("\\h", " ")
        s = s:gsub("[\r\n]+", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
        return s
    end

    local function parse_ts(h, m, s, ms)
        return (tonumber(h) or 0) * 3600 + (tonumber(m) or 0) * 60 + (tonumber(s) or 0) + (tonumber(ms) or 0) / 1000
    end

    local function parse_srt_vtt(raw)
        local lines = {}
        local text = (raw or ""):gsub("^\239\187\191", ""):gsub("\r\n", "\n"):gsub("\r", "\n")
        local last_txt, last_t = nil, -99
        for block in (text .. "\n\n"):gmatch("(.-)\n\n+") do
            local h, m, s, ms = block:match("(%d+):(%d%d):(%d%d)[,%.,](%d%d%d)%s*%-%->")
            local start_t = nil
            if h then
                start_t = parse_ts(h, m, s, ms)
            else
                local m2, s2, ms2 = block:match("(%d%d):(%d%d)[,%.,](%d%d%d)%s*%-%->")
                if m2 then start_t = parse_ts(0, m2, s2, ms2) end
            end
            if start_t then
                local body = block:gsub("^.-%-%->[^\n]*\n?", "")
                local cleaned = clean_sub_text(body)
                if cleaned ~= "" and not (cleaned == last_txt and math.abs(start_t - last_t) < 0.25) then
                    lines[#lines + 1] = { t = start_t, text = cleaned }
                    last_txt, last_t = cleaned, start_t
                    if #lines >= MAX_CUES then break end
                end
            end
        end
        return lines
    end

    local function parse_ass(raw)
        local lines = {}
        local text = (raw or ""):gsub("^\239\187\191", ""):gsub("\r\n", "\n"):gsub("\r", "\n")
        local last_txt, last_t = nil, -99
        for line in text:gmatch("[^\n]+") do
            local payload = line:match("^Dialogue:%s*(.+)$")
            if payload then
                -- Standard ASS: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text (10 fields)
                local fields = {}
                local pos = 1
                for _ = 1, 9 do
                    local c = payload:find(",", pos, true)
                    if not c then break end
                    fields[#fields + 1] = payload:sub(pos, c - 1)
                    pos = c + 1
                end
                if #fields == 9 then
                    local h, m, s, cs = fields[2]:match("(%d+):(%d%d):(%d%d)%.(%d%d)")
                    if h then
                        local start_t = (tonumber(h) or 0) * 3600 + (tonumber(m) or 0) * 60 + (tonumber(s) or 0) + (tonumber(cs) or 0) / 100
                        local cleaned = clean_sub_text(payload:sub(pos))
                        if cleaned ~= "" and not (cleaned == last_txt and math.abs(start_t - last_t) < 0.25) then
                            lines[#lines + 1] = { t = start_t, text = cleaned }
                            last_txt, last_t = cleaned, start_t
                            if #lines >= MAX_CUES then break end
                        end
                    end
                end
            end
        end
        table.sort(lines, function(a, b) return a.t < b.t end)
        return lines
    end

    local function parse_microdvd(raw)
        local lines = {}
        local text = (raw or ""):gsub("^\239\187\191", ""):gsub("\r\n", "\n"):gsub("\r", "\n")
        local fps = mp.get_property_number("container-fps")
            or mp.get_property_number("estimated-vf-fps")
            or 23.976
        if not fps or fps <= 0 then fps = 23.976 end

        -- Pre-scan first 5 non-empty lines for a MicroDVD FPS header ({0|1}{0|1}<fps>),
        -- which can sit on line 2+ after a translator/release credit line.
        local header_idx = nil
        local seen_nonempty = 0
        local scan_idx = 0
        for line in text:gmatch("[^\n]+") do
            scan_idx = scan_idx + 1
            if line:match("%S") then
                seen_nonempty = seen_nonempty + 1
                local f1s, f2s, payload = line:match("^%s*{(%d+)}{(%d+)}(.*)$")
                if f1s and f2s then
                    local f1, f2 = tonumber(f1s), tonumber(f2s)
                    local hdr_fps = tonumber((payload or ""):match("^%s*(%d+%.?%d*)%s*$"))
                    if f1 and f2 and f1 == f2 and f1 <= 1 and hdr_fps and hdr_fps >= 10 and hdr_fps <= 120 then
                        fps = hdr_fps
                        header_idx = scan_idx
                        break
                    end
                end
                if seen_nonempty >= 5 then break end
            end
        end

        local last_txt, last_t = nil, -99
        local cur_idx = 0
        for line in text:gmatch("[^\n]+") do
            cur_idx = cur_idx + 1
            if cur_idx ~= header_idx then
                local f1s, f2s, payload = line:match("^%s*{(%d+)}{(%d+)}(.*)$")
                if f1s and f2s then
                    local f1 = tonumber(f1s)
                    if payload and f1 then
                        local start_t = f1 / fps
                        -- MicroDVD uses '|' for line breaks and leading '/' for italic lines
                        local body = payload:gsub("|", " "):gsub("%f[%S]/", "")
                        local cleaned = clean_sub_text(body)
                        if cleaned ~= "" and not (cleaned == last_txt and math.abs(start_t - last_t) < 0.25) then
                            lines[#lines + 1] = { t = start_t, text = cleaned }
                            last_txt, last_t = cleaned, start_t
                            if #lines >= MAX_CUES then break end
                        end
                    end
                end
            end
        end
        return lines
    end

    local function parse_subtitle_file(path)
        local info = utils.file_info(path)
        if not info or info.is_dir then return nil end
        if info.size and info.size > MAX_SUB_BYTES then
            return nil, "oversized"
        end
        local f = io.open(path, "rb")
        if not f then return nil end
        local raw = f:read("*all")
        f:close()
        if not raw or raw == "" then return {} end
        local ext = (path:match("%.([^%.]+)$") or ""):lower()
        if ext == "ass" or ext == "ssa" or raw:find("\nDialogue:", 1, true) then
            return parse_ass(raw)
        end
        local head = raw:gsub("^\239\187\191", "")
        if head:find("^%s*{%d+}{%d+}") or head:find("\n{%d+}{%d+}") then
            return parse_microdvd(raw)
        end
        return parse_srt_vtt(raw)
    end

    local function show_dialogue_picker(lines, sub_title)
        if not lines or #lines == 0 then
            toast("warn", "qol-dial", "No searchable dialogue lines found in active subtitle", 2.8)
            return
        end
        local cur_t = mp.get_property_number("time-pos", 0) or 0
        if mx_picker_ready() and open_mx_picker({
            mode = "sub_lines",
            title = (sub_title and sub_title ~= "") and ("Dialogue: " .. short_text(sub_title, 28)) or "Search Dialogue",
            lines = lines,
            cur_time = cur_t,
        }) then
            return
        end
        local items = {}
        for _, ln in ipairs(lines) do
            items[#items + 1] = fmt_time(ln.t) .. "  " .. ln.text
        end
        mp_input.select({
            prompt = "Search Dialogue:",
            items = items,
            submit = function(idx)
                local ln = lines[idx]
                if ln then mp.commandv("seek", math.max(0, ln.t - 0.15), "absolute", "exact") end
            end,
        })
    end

    local function open_dialogue_seeker()
        if mp.get_property_bool("idle-active", true) then return end
        if indexing then return end
        local tracks = mp.get_property_native("track-list") or {}
        local sel_sub = nil
        local emb_idx = 0
        local sel_emb_idx = 0
        for _, t in ipairs(tracks) do
            if t.type == "sub" then
                if t.selected then
                    sel_sub = t
                    sel_emb_idx = emb_idx
                    break
                end
                if not t.external then emb_idx = emb_idx + 1 end
            end
        end
        if not sel_sub then
            toast("warn", "qol-dial", "No active subtitle track to search", 2.6)
            return
        end
        local codec = tostring(sel_sub.codec or ""):lower()
        if bitmap_codecs[codec] then
            toast("warn", "qol-dial", "Dialogue search requires text subtitles (SRT/ASS/VTT)", 3.0)
            return
        end

        local vid = normalize_path(mp.get_property("path") or "") or ""
        local cache_key = vid .. "|" .. tostring(sel_sub.id)
        local sub_title = sel_sub.title or sel_sub.lang or ""
        if dialogue_cache[cache_key] then
            show_dialogue_picker(dialogue_cache[cache_key], sub_title)
            return
        end

        if sel_sub.external then
            local ext_p = sel_sub["external-filename"] or ""
            if ext_p ~= "" and not ext_p:match("^[%a%+%-%.]+://") then
                local norm = normalize_path(ext_p)
                if norm and utils.file_info(norm) then
                    local lines, perr = parse_subtitle_file(norm)
                    if perr == "oversized" then
                        toast("warn", "qol-dial", "Subtitle file too large to index (>16 MB)", 3.2)
                        return
                    end
                    cache_put(cache_key, lines)
                    show_dialogue_picker(lines, sub_title)
                    return
                end
            end
            toast("warn", "qol-dial", "Dialogue search requires a local file or embedded subtitle track", 3.0)
            return
        end

        if vid == "" or vid:match("^[%a%+%-%.]+://") then
            toast("warn", "qol-dial", "Dialogue search requires a local video or external subtitle file", 3.0)
            return
        end

        -- Embedded text subtitle: extract asynchronously via FFmpeg into unique temp .srt
        local tmp_dir = os.getenv("TMPDIR") or os.getenv("TEMP") or "/tmp"
        dial_seq = dial_seq + 1
        local my_seq = dial_seq
        local tmp_srt = native_path(utils.join_path(tmp_dir, string.format(
            "mpv_notty_sub_%d_%d_%d_%s.srt",
            os.time(), my_seq, math.random(100000, 999999), tostring(sel_sub.id))))
        active_tmp_srt = tmp_srt
        local map_spec = sel_sub["ff-index"] and ("0:" .. tostring(sel_sub["ff-index"])) or ("0:s:" .. tostring(sel_emb_idx))
        indexing = true
        toast("info", "qol-dial", "Indexing subtitles...", 8.0, true)

        active_extract_proc = mp.command_native_async({
            name = "subprocess",
            playback_only = true,
            capture_stdout = true,
            capture_stderr = true,
            args = { "ffmpeg", "-y", "-nostdin", "-v", "error", "-i", vid, "-map", map_spec, "-f", "srt", tmp_srt },
        }, function(ok, res)
            if my_seq ~= dial_seq then
                os.remove(tmp_srt)
                return
            end
            indexing = false
            active_extract_proc = nil
            if active_tmp_srt == tmp_srt then active_tmp_srt = nil end
            mp.commandv("script-message-to", "modernx", "modernx-toast-clear", "qol-dial")
            if not ok or (res and res.error_string == "init") then
                os.remove(tmp_srt)
                toast("warn", "qol-dial", "FFmpeg required to index embedded subtitles", 3.6, true)
                return
            end
            if not res or res.status ~= 0 or not utils.file_info(tmp_srt) then
                os.remove(tmp_srt)
                toast("warn", "qol-dial", "Could not extract embedded subtitle track", 3.0, true)
                return
            end
            local lines, perr = parse_subtitle_file(tmp_srt)
            os.remove(tmp_srt)
            if perr == "oversized" then
                toast("warn", "qol-dial", "Embedded subtitle too large to index (>16 MB)", 3.2, true)
                return
            end
            if normalize_path(mp.get_property("path") or "") == vid then
                cache_put(cache_key, lines)
                show_dialogue_picker(lines, sub_title)
            end
        end)
    end

    mp.register_script_message("sub-dialogue-search", open_dialogue_seeker)
    mp.add_key_binding(nil, "sub-dialogue-search", open_dialogue_seeker)
    mp.register_script_message("sub-dialogue-seek", function(t_str)
        local t = tonumber(t_str)
        if not t then return end
        mp.commandv("seek", math.max(0, t - 0.15), "absolute", "exact")
    end)
end

-- =============================================================================
-- 19. Hold Space for 2.0x Speed (Tap = Pause, Hold >= 0.25s = 2x Speed + HUD)
-- =============================================================================
do
    local hold_timer = nil
    local hold_active = false
    local pre_hold_speed = nil

    local function cancel_hold(restore)
        if hold_timer then hold_timer:kill(); hold_timer = nil end
        if hold_active then
            hold_active = false
            if restore and pre_hold_speed then
                mp.set_property_number("speed", pre_hold_speed)
            end
            pre_hold_speed = nil
            mp.set_property("user-data/qol/speed-hold", "")
        end
    end

    mp.add_key_binding(nil, "space-hold-speed", function(ev)
        if mp.get_property_bool("idle-active", true) then return end
        local kind = ev and ev.event or "press"
        if kind == "press" then
            mp.commandv("cycle", "pause")
            return
        end
        if kind == "down" then
            if hold_timer then hold_timer:kill() end
            hold_timer = mp.add_timeout(0.25, function()
                hold_timer = nil
                hold_active = true
                pre_hold_speed = mp.get_property_number("speed", 1.0) or 1.0
                local target = math.min(4.0, math.max(2.0, pre_hold_speed * 2.0))
                mp.set_property_number("speed", target)
                mp.set_property("user-data/qol/speed-hold", string.format("%.1f×", target))
            end)
        elseif kind == "up" then
            if hold_timer then
                hold_timer:kill()
                hold_timer = nil
                mp.commandv("cycle", "pause")
            elseif hold_active then
                cancel_hold(true)
            end
        end
    end, { complex = true })

    mp.observe_property("focused", "bool", function(_, focused)
        if focused == false then cancel_hold(true) end
    end)
    mp.observe_property("window-minimized", "bool", function(_, minimized)
        if minimized == true then cancel_hold(true) end
    end)
    mp.register_event("end-file", function() cancel_hold(true) end)
    mp.register_event("shutdown", function() cancel_hold(true) end)
end

-- =============================================================================
-- 20. Autocrop Black Bars (Alt+C)
-- =============================================================================
do
    local autocrop_active = false
    local crop_timer = nil

    local function clear_autocrop()
        if crop_timer then crop_timer:kill(); crop_timer = nil end
        remove_filter_if_present("vf", "notty-cropdetect")
        remove_filter_if_present("vf", "notty-crop")
        autocrop_active = false
        mp.set_property_bool("user-data/qol/autocrop-active", false)
    end

    local function toggle_autocrop()
        if mp.get_property_bool("idle-active", true) then return end
        if autocrop_active or crop_timer then
            clear_autocrop()
            toast("info", "qol-crop", "Autocrop: OFF", 2.0)
            return
        end

        remove_filter_if_present("vf", "notty-crop")
        remove_filter_if_present("vf", "notty-cropdetect")
        mp.commandv("vf", "add", "@notty-cropdetect:lavfi=[cropdetect=limit=16:round=2:reset=0]")

        local tries = 0
        local function sample_crop()
            crop_timer = nil
            tries = tries + 1
            local meta = mp.get_property_native("vf-metadata/notty-cropdetect")
            local w = meta and tonumber(meta["lavfi.cropdetect.w"]) or nil
            local h = meta and tonumber(meta["lavfi.cropdetect.h"]) or nil
            local x = meta and tonumber(meta["lavfi.cropdetect.x"]) or nil
            local y = meta and tonumber(meta["lavfi.cropdetect.y"]) or nil
            if (not w or not h) and tries < 4 then
                crop_timer = mp.add_timeout(0.18, sample_crop)
                return
            end
            remove_filter_if_present("vf", "notty-cropdetect")
            local vid_w = mp.get_property_number("video-params/w", 0) or 0
            local vid_h = mp.get_property_number("video-params/h", 0) or 0
            local left = x or 0
            local right = (w and x) and (vid_w - (x + w)) or 0
            local top = y or 0
            local bottom = (h and y) and (vid_h - (y + h)) or 0
            local sym_ok = math.abs(left - right) <= 16 and math.abs(top - bottom) <= 16
            local has_bars = (top >= 12 and bottom >= 12) or (left >= 12 and right >= 12)
            if w and h and x and y and w >= 160 and h >= 90
                and sym_ok and has_bars
                and (w / h) >= 0.5 and (w / h) <= 4.0 then
                mp.commandv("vf", "add", string.format("@notty-crop:lavfi=[crop=%d:%d:%d:%d]", w, h, x, y))
                autocrop_active = true
                mp.set_property_bool("user-data/qol/autocrop-active", true)
                toast("success", "qol-crop", string.format("Autocrop: %d×%d", w, h), 2.4)
            else
                autocrop_active = false
                mp.set_property_bool("user-data/qol/autocrop-active", false)
                toast("info", "qol-crop", "No black bars detected", 2.2)
            end
        end

        crop_timer = mp.add_timeout(0.55, sample_crop)
    end

    mp.register_event("end-file", clear_autocrop)
    mp.register_script_message("toggle-autocrop", toggle_autocrop)
    mp.add_key_binding(nil, "toggle-autocrop", toggle_autocrop)
end

-- =============================================================================
-- 21. Sleep Timer (End of File / Countdown + 5-Second Smooth Volume Fade-Out)
-- =============================================================================
do
    local sleep_mode = nil -- nil | "eof" | "timer"
    local sleep_end_time = nil
    local sleep_tick = nil
    local fade_timer = nil
    local fade_orig_vol = nil
    local fade_active = false
    local last_sleep_txt = ""

    local function sleep_status_text()
        if sleep_mode == "eof" then return "End of file" end
        if sleep_mode == "timer" and sleep_end_time then
            local left = math.max(0, math.ceil(sleep_end_time - mp.get_time()))
            if left >= 60 then
                return string.format("%dm", math.ceil(left / 60))
            end
            return string.format("%ds", left)
        end
        return ""
    end

    local function sync_sleep_prop()
        local txt = sleep_status_text()
        if txt ~= last_sleep_txt then
            last_sleep_txt = txt
            mp.set_property("user-data/qol/sleep-timer", txt)
        end
    end

    local function abort_sleep_fade()
        if fade_timer then fade_timer:kill(); fade_timer = nil end
        if fade_active and fade_orig_vol ~= nil then
            mp.set_property_number("volume", fade_orig_vol)
        end
        fade_active = false
        fade_orig_vol = nil
    end

    local function cancel_sleep_timer(silent)
        if sleep_tick then sleep_tick:kill(); sleep_tick = nil end
        if fade_timer then fade_timer:kill(); fade_timer = nil end
        if fade_active and fade_orig_vol ~= nil then
            mp.set_property_number("volume", fade_orig_vol)
        end
        fade_active = false
        fade_orig_vol = nil
        sleep_mode = nil
        sleep_end_time = nil
        sync_sleep_prop()
        if not silent then
            toast("info", "qol-sleep", "Sleep Timer cancelled", 2.2)
        end
    end

    local function trigger_sleep_fade()
        if fade_active then return end
        fade_active = true
        if sleep_tick then sleep_tick:kill(); sleep_tick = nil end
        fade_orig_vol = mp.get_property_number("volume", 100) or 100
        local steps = 20
        local cur_step = 0
        fade_timer = mp.add_periodic_timer(0.25, function()
            cur_step = cur_step + 1
            if cur_step >= steps then
                if fade_timer then fade_timer:kill(); fade_timer = nil end
                mp.set_property_bool("pause", true)
                local restore_v = fade_orig_vol or 100
                fade_active = false
                fade_orig_vol = nil
                sleep_mode = nil
                sleep_end_time = nil
                sync_sleep_prop()
                mp.set_property_number("volume", restore_v)
                toast("info", "qol-sleep", "Sleep Timer: Playback paused", 3.0)
            else
                local frac = 1 - (cur_step / steps)
                mp.set_property_number("volume", math.max(0, math.floor(fade_orig_vol * frac + 0.5)))
            end
        end)
    end

    local function set_sleep_timer(key)
        if key == "cancel" or key == "off" or key == "" then
            cancel_sleep_timer(false)
            return
        end
        cancel_sleep_timer(true)
        if key == "eof" then
            sleep_mode = "eof"
            sync_sleep_prop()
            toast("success", "qol-sleep", "Sleep Timer: Pause at end of current file", 2.6)
            return
        end
        local mins = tonumber(key)
        if not mins or mins <= 0 then return end
        sleep_mode = "timer"
        sleep_end_time = mp.get_time() + mins * 60
        sync_sleep_prop()
        sleep_tick = mp.add_periodic_timer(1.0, function()
            if sleep_mode ~= "timer" or not sleep_end_time then
                if sleep_tick then sleep_tick:kill(); sleep_tick = nil end
                return
            end
            local left = sleep_end_time - mp.get_time()
            sync_sleep_prop()
            if left <= 5.0 then
                trigger_sleep_fade()
            end
        end)
        toast("success", "qol-sleep", string.format("Sleep Timer: %d minutes", mins), 2.6)
    end

    mp.observe_property("time-remaining", "number", function(_, rem)
        if sleep_mode ~= "eof" or rem == nil then return end
        if not fade_active and rem <= 5.5 and rem > 0 then
            trigger_sleep_fade()
        elseif fade_active and rem > 8.0 then
            -- User rewound out of the final fade window: abort fade and restore volume, keeping eof armed
            abort_sleep_fade()
        end
    end)

    mp.register_event("end-file", function(ev)
        if fade_active and ev and ev.reason ~= "eof" then
            abort_sleep_fade()
        end
    end)

    mp.observe_property("eof-reached", "bool", function(_, reached)
        if sleep_mode == "eof" and reached then
            cancel_sleep_timer(true)
            mp.set_property_bool("pause", true)
            toast("info", "qol-sleep", "Sleep Timer: Playback paused at end of file", 3.0)
        end
    end)

    local function open_sleep_timer_menu()
        local status = sleep_status_text()
        local options = {}
        if status ~= "" then
            options[#options + 1] = { key = "cancel", label = "Cancel Sleep Timer", badge = status, active = true }
        end
        options[#options + 1] = { key = "eof", label = "End of Current File", active = (sleep_mode == "eof") }
        for _, m in ipairs({ 15, 30, 45, 60 }) do
            options[#options + 1] = { key = tostring(m), label = string.format("%d Minutes", m) }
        end
        if mx_picker_ready() and open_mx_picker({
            mode = "sleep_timer",
            status = status,
            options = options,
        }) then
            return
        end
        local labels = {}
        for _, o in ipairs(options) do labels[#labels + 1] = o.label end
        mp_input.select({
            prompt = "Sleep Timer:",
            items = labels,
            submit = function(idx)
                if options[idx] then set_sleep_timer(options[idx].key) end
            end,
        })
    end

    mp.register_script_message("sleep-timer-menu", open_sleep_timer_menu)
    mp.add_key_binding(nil, "sleep-timer-menu", open_sleep_timer_menu)
    mp.register_script_message("sleep-timer-set", set_sleep_timer)
    mp.register_event("shutdown", function() cancel_sleep_timer(true) end)
end
