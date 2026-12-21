#!/usr/bin/env bash
# ==============================================================================
# install.sh — mpv-notty installer for Linux (Wayland & X11)
#   Zero binaries committed to git: fetches official upstream releases
#   (ModernX + flag-assets + Fluent icons, thumbfast, autoload, Anime4K Fast v4)
#   and installs Linux-adapted configs cleanly into ${XDG_CONFIG_HOME:-~/.config}/mpv.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"

CONFIG_ROOT="${XDG_CONFIG_HOME:-$HOME/.config}"
CONFIG_DIR="$CONFIG_ROOT/mpv"

MODE=""
GPU_PROFILE=""
THEME=""
ASSUME_YES=0

# Colors (disabled cleanly if not a TTY)
if [[ -t 1 ]]; then
    C_RED='\033[0;31m'
    C_GREEN='\033[0;32m'
    C_YELLOW='\033[0;33m'
    C_CYAN='\033[0;36m'
    C_BOLD='\033[1m'
    C_DIM='\033[2m'
    C_RESET='\033[0m'
else
    C_RED='' C_GREEN='' C_YELLOW='' C_CYAN='' C_BOLD='' C_DIM='' C_RESET=''
fi

usage() {
    cat <<'EOF'
Usage: ./installer/install.sh [OPTIONS]

Options:
  -y, --yes                       Non-interactive install (accept defaults for unset options)
  --mode <full|minimal>           full (default): UI + scripts + Anime4K v4 Fast shaders
                                  minimal: UI + scripts (skip Anime4K shaders)
  --gpu <laptop|dedicated>        laptop (default): cool, quiet, 4K-safe
                                  dedicated: enables profile=high-quality in mpv.conf
  --theme <coral|amber|cyan|silver>
                                  Accent palette for ModernX (default: coral)
  -h, --help                      Show this help message

Environment:
  XDG_CONFIG_HOME                 Install target root (default: $HOME/.config -> ~/.config/mpv)
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -y|--yes)
            ASSUME_YES=1
            shift
            ;;
        --mode)
            [[ $# -ge 2 ]] || { echo "Error: --mode requires a value (full|minimal)" >&2; exit 1; }
            MODE="$(echo "$2" | tr '[:upper:]' '[:lower:]')"
            shift 2
            ;;
        --mode=*)
            MODE="$(echo "${1#*=}" | tr '[:upper:]' '[:lower:]')"
            shift
            ;;
        --gpu)
            [[ $# -ge 2 ]] || { echo "Error: --gpu requires a value (laptop|dedicated)" >&2; exit 1; }
            GPU_PROFILE="$(echo "$2" | tr '[:upper:]' '[:lower:]')"
            shift 2
            ;;
        --gpu=*)
            GPU_PROFILE="$(echo "${1#*=}" | tr '[:upper:]' '[:lower:]')"
            shift
            ;;
        --theme)
            [[ $# -ge 2 ]] || { echo "Error: --theme requires a value (coral|amber|cyan|silver)" >&2; exit 1; }
            THEME="$(echo "$2" | tr '[:upper:]' '[:lower:]')"
            shift 2
            ;;
        --theme=*)
            THEME="$(echo "${1#*=}" | tr '[:upper:]' '[:lower:]')"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: Unknown option '$1'" >&2
            usage >&2
            exit 1
            ;;
    esac
done

# Validate explicit flag values
if [[ -n "$MODE" && "$MODE" != "full" && "$MODE" != "minimal" ]]; then
    echo "Error: Invalid --mode '$MODE' (expected: full or minimal)" >&2
    exit 1
fi
if [[ -n "$GPU_PROFILE" && "$GPU_PROFILE" != "laptop" && "$GPU_PROFILE" != "dedicated" ]]; then
    echo "Error: Invalid --gpu '$GPU_PROFILE' (expected: laptop or dedicated)" >&2
    exit 1
fi
if [[ -n "$THEME" && "$THEME" != "coral" && "$THEME" != "amber" && "$THEME" != "cyan" && "$THEME" != "silver" ]]; then
    echo "Error: Invalid --theme '$THEME' (expected: coral, amber, cyan, or silver)" >&2
    exit 1
fi

echo ""
printf "${C_RED}  ==========================================${C_RESET}\n"
printf "${C_BOLD}    mpv-notty  |  Linux Setup (Wayland & X11)${C_RESET}\n"
printf "${C_RED}  ==========================================${C_RESET}\n"
echo ""

# Check required installer tools
for req in curl python3; do
    if ! command -v "$req" >/dev/null 2>&1; then
        printf "${C_RED}Error: '%s' is required to run this installer.${C_RESET}\n" "$req" >&2
        echo "Install it via your package manager:" >&2
        echo "  Arch / CachyOS: sudo pacman -S curl python" >&2
        echo "  Debian / Ubuntu: sudo apt install curl python3" >&2
        echo "  Fedora: sudo dnf install curl python3" >&2
        exit 1
    fi
done

# Interactive prompts (skipped if --yes or stdin is not a TTY)
INTERACTIVE=0
if [[ "$ASSUME_YES" -eq 0 && -t 0 ]]; then
    INTERACTIVE=1
fi

if [[ -z "$MODE" ]]; then
    if [[ "$INTERACTIVE" -eq 1 ]]; then
        printf "${C_CYAN}Choose install mode:${C_RESET}\n"
        echo "  [1] Full    (Recommended — ModernX UI, QoL suite, thumbfast, autoload + Anime4K v4 Fast shaders)"
        echo "  [2] Minimal (Lightweight — ModernX UI, QoL suite, thumbfast, autoload; skips Anime4K shaders)"
        printf "Enter 1 or 2 [default: 1]: "
        read -r pick || pick=""
        if [[ "$pick" == "2" ]]; then MODE="minimal"; else MODE="full"; fi
    else
        MODE="full"
    fi
fi

if [[ -z "$GPU_PROFILE" ]]; then
    if [[ "$INTERACTIVE" -eq 1 ]]; then
        echo ""
        printf "${C_CYAN}GPU / Performance profile:${C_RESET}\n"
        echo "  [1] Laptop / Integrated GPU (Recommended — cool, quiet, 4K-safe)"
        echo "  [2] Dedicated GPU (GTX / RTX / RX — enables profile=high-quality)"
        printf "Enter 1 or 2 [default: 1]: "
        read -r gpick || gpick=""
        if [[ "$gpick" == "2" ]]; then GPU_PROFILE="dedicated"; else GPU_PROFILE="laptop"; fi
    else
        GPU_PROFILE="laptop"
    fi
fi

if [[ -z "$THEME" ]]; then
    if [[ "$INTERACTIVE" -eq 1 ]]; then
        echo ""
        printf "${C_CYAN}Accent theme:${C_RESET}\n"
        echo "  [1] Nocturne Coral   (Default — warm cinema vermilion)"
        echo "  [2] Studio Amber     (Warm golden-amber)"
        echo "  [3] Slate Cyan       (Cool minimalist teal-cyan)"
        echo "  [4] Monochrome Silver (Distraction-free greyscale)"
        printf "Enter 1, 2, 3, or 4 [default: 1]: "
        read -r tpick || tpick=""
        case "$tpick" in
            2) THEME="amber" ;;
            3) THEME="cyan" ;;
            4) THEME="silver" ;;
            *) THEME="coral" ;;
        esac
    else
        THEME="coral"
    fi
fi

printf "${C_DIM}Target: %s | Mode: %s | GPU: %s | Theme: %s${C_RESET}\n" "$CONFIG_DIR" "$MODE" "$GPU_PROFILE" "$THEME"

SCRIPTS_DIR="$CONFIG_DIR/scripts"
SCRIPT_OPTS_DIR="$CONFIG_DIR/script-opts"
SHADERS_DIR="$CONFIG_DIR/shaders"
FONTS_DIR="$CONFIG_DIR/fonts"
TOOLS_DIR="$CONFIG_DIR/tools"
INSTALLER_DIR="$CONFIG_DIR/installer"

# Preserve any existing config cleanly with a timestamped backup
if [[ -d "$CONFIG_DIR" ]] && [[ -n "$(ls -A "$CONFIG_DIR" 2>/dev/null)" ]]; then
    STAMP="$(date +%Y%m%d-%H%M%S)"
    BACKUP_DIR="$CONFIG_ROOT/mpv-backup-before-notty-$STAMP"
    if [[ -e "$BACKUP_DIR" ]]; then
        BACKUP_DIR="${BACKUP_DIR}-$$"
    fi

    if [[ -f "$CONFIG_DIR/VERSION" || -f "$CONFIG_DIR/scripts/qol.lua" ]]; then
        cp -a "$CONFIG_DIR" "$BACKUP_DIR"
        echo ""
        printf "${C_CYAN}Backed up your existing mpv-notty config to: %s${C_RESET}\n" "$BACKUP_DIR"
        printf "${C_DIM}(Existing watch history, bookmarks & preferences will be preserved.)${C_RESET}\n"
    else
        mv "$CONFIG_DIR" "$BACKUP_DIR"
        echo ""
        printf "${C_CYAN}Backed up your existing mpv config to: %s${C_RESET}\n" "$BACKUP_DIR"
        printf "${C_DIM}(Running uninstall.sh will offer to restore it automatically.)${C_RESET}\n"
    fi
fi

mkdir -p "$CONFIG_DIR" "$SCRIPTS_DIR" "$SCRIPT_OPTS_DIR" "$SHADERS_DIR" "$FONTS_DIR" "$TOOLS_DIR" "$INSTALLER_DIR"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mpv_notty_dl.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

# ------------------------------------------------------------------------------
# 1. Download upstream scripts, UI, icons & Anime4K v4 Fast shaders
# ------------------------------------------------------------------------------
echo ""
if [[ "$MODE" == "full" ]]; then
    printf "${C_YELLOW}[1/4] Downloading ModernX UI, thumbfast, autoload & Anime4K v4 Fast shaders...${C_RESET}\n"
else
    printf "${C_YELLOW}[1/4] Downloading ModernX UI, thumbfast & autoload (minimal mode)...${C_RESET}\n"
fi

DESUKA_BASE="https://raw.githubusercontent.com/AlwaysBorderRadius/mpv-desuka/main/portable_config"
curl -fsSL -o "$SCRIPTS_DIR/modernx.lua" "$DESUKA_BASE/scripts/modernx.lua"
curl -fsSL -o "$SCRIPTS_DIR/flag-assets.lua" "$DESUKA_BASE/scripts/flag-assets.lua"
curl -fsSL -o "$FONTS_DIR/fluent-system-icons.ttf" "$DESUKA_BASE/fonts/fluent-system-icons.ttf"

curl -fsSL -o "$SCRIPTS_DIR/thumbfast.lua" "https://raw.githubusercontent.com/po5/thumbfast/master/thumbfast.lua"
curl -fsSL -o "$SCRIPTS_DIR/autoload.lua" "https://raw.githubusercontent.com/mpv-player/mpv/master/TOOLS/lua/autoload.lua"

if [[ "$MODE" == "full" ]]; then
    A4K_JSON="$TMP_DIR/anime4k_release.json"
    curl -fsSL -H "User-Agent: mpv-notty-installer" \
        -o "$A4K_JSON" \
        "https://api.github.com/repos/bloc97/Anime4K/releases/latest"

    A4K_URL="$(python3 - "$A4K_JSON" <<'PY'
import json, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
for a in data.get("assets", []):
    name = a.get("name", "")
    if name.startswith("Anime4K_v") and name.endswith(".zip"):
        print(a["browser_download_url"])
        sys.exit(0)
sys.exit(1)
PY
)"
    A4K_ZIP="$TMP_DIR/anime4k.zip"
    curl -fsSL -o "$A4K_ZIP" "$A4K_URL"

    python3 - "$A4K_ZIP" "$SHADERS_DIR" <<'PY'
import os, sys, zipfile

wanted = {
    "Anime4K_Clamp_Highlights.glsl",
    "Anime4K_Restore_CNN_M.glsl",
    "Anime4K_Restore_CNN_Soft_M.glsl",
    "Anime4K_Upscale_CNN_x2_M.glsl",
    "Anime4K_AutoDownscalePre_x2.glsl",
    "Anime4K_AutoDownscalePre_x4.glsl",
    "Anime4K_Upscale_CNN_x2_S.glsl",
}

zip_path, out_dir = sys.argv[1], sys.argv[2]
found = set()
with zipfile.ZipFile(zip_path) as zf:
    for info in zf.infolist():
        base = os.path.basename(info.filename)
        if base in wanted and base not in found and not info.is_dir():
            with zf.open(info) as src, open(os.path.join(out_dir, base), "wb") as dst:
                dst.write(src.read())
            found.add(base)

missing = wanted - found
if missing:
    print(f"Warning: Missing Anime4K shaders: {', '.join(sorted(missing))}", file=sys.stderr)
PY
fi

# ------------------------------------------------------------------------------
# 2. Patch ModernX cleanly (all install.ps1 enhancements + right-click toggle)
# ------------------------------------------------------------------------------
printf "${C_YELLOW}[2/4] Applying ModernX enhancements (keyboard nav, quality hook & right-click menu)...${C_RESET}\n"

python3 - "$SCRIPTS_DIR/modernx.lua" <<'PY'
import sys

mx_path = sys.argv[1]
with open(mx_path, "r", encoding="utf-8") as f:
    text = f.read().replace("\r\n", "\n")

patches = [
    (
        "strip #@state tags",
        'local menupath = rest:sub(mi + 6):match("^%s*(.-)%s*$")',
        'local menupath = rest:sub(mi + 6):gsub("%s*#.*$", ""):match("^%s*(.-)%s*$")',
    ),
    (
        "screenshot button hook",
        'mp.commandv("script-message-to", "custom_screenshot_folder", "custom_screenshot_folder-shot", user_opts.screenshot_flag) -- >>> EDIT Desuka <<< -- numbered via script, never collides',
        'mp.commandv("script-binding", "qol/screenshot")',
    ),
    (
        "arrow-key adv_menu navigation",
        '''function adv_menu_show(node, header, parent, trail, offset)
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
end''',
        '''function adv_menu_nav_bind()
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
end''',
    ),
    (
        "adv_menu keyboard highlight",
        '''                local hovered = mx >= r.x0 and mx <= r.x1 and my >= r.y0 and my <= r.y1
                local pressed = (m.pressed == r.index) and hovered
                if pressed then
                    ass:new_event()
                    ass:pos(0, 0)
                    ass:an(7)
                    ass:append("{\\\\blur0\\\\bord0\\\\1c&H" .. osc_color_convert(user_opts.seekbarfg_color) .. "\\\\alpha&H" .. fa .. "&}")
                    ass:draw_start()
                    ass:round_rect_cw(r.x0 + 3, r.y0 + dy + 1, r.x1 - 3, r.y1 + dy - 1,
                        math.max(0, math.min(row_r, (r.y1 - r.y0) / 2 - 1)))
                    ass:draw_stop()
                elseif hovered then
                    ass:new_event()
                    ass:pos(0, 0)
                    ass:an(7)
                    ass:append("{\\\\blur0\\\\bord0\\\\1c&H3A3A3A&\\\\alpha&H" .. fa .. "&}")
                    ass:draw_start()
                    ass:round_rect_cw(r.x0 + 3, r.y0 + dy + 1, r.x1 - 3, r.y1 + dy - 1,
                        math.max(0, math.min(row_r, (r.y1 - r.y0) / 2 - 1)))
                    ass:draw_stop()
                end''',
        '''                local hovered = mx >= r.x0 and mx <= r.x1 and my >= r.y0 and my <= r.y1
                if hovered then m.selected = r.index end
                local kb_sel = allow_hover and (m.selected == r.index)
                local pressed = (m.pressed == r.index) and hovered
                if pressed then
                    ass:new_event()
                    ass:pos(0, 0)
                    ass:an(7)
                    ass:append("{\\\\blur0\\\\bord0\\\\1c&H" .. osc_color_convert(user_opts.seekbarfg_color) .. "\\\\alpha&H" .. fa .. "&}")
                    ass:draw_start()
                    ass:round_rect_cw(r.x0 + 3, r.y0 + dy + 1, r.x1 - 3, r.y1 + dy - 1,
                        math.max(0, math.min(row_r, (r.y1 - r.y0) / 2 - 1)))
                    ass:draw_stop()
                elseif hovered or kb_sel then
                    ass:new_event()
                    ass:pos(0, 0)
                    ass:an(7)
                    ass:append("{\\\\blur0\\\\bord0\\\\1c&H" .. (hovered and "2E2E38" or osc_color_convert(user_opts.seekbarfg_color)) .. "\\\\alpha&H" .. (hovered and fa or string.format("%02X", math.floor((1 - 0.32 * fade) * 255 + 0.5))) .. "&}")
                    ass:draw_start()
                    ass:round_rect_cw(r.x0 + 3, r.y0 + dy + 1, r.x1 - 3, r.y1 + dy - 1,
                        math.max(0, math.min(row_r, (r.y1 - r.y0) / 2 - 1)))
                    ass:draw_stop()
                end''',
    ),
    (
        "cy_video stream quality hook",
        '''    -- video tracks button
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
        end''',
        '''    -- video tracks button (opens Stream Quality Switcher on YouTube / web streams)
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
        end''',
    ),
    (
        "toggle-adv-menu right-click binding",
        'mp.register_script_message("toggle-shader-menu", function() toggle_shader_menu() end)',
        'mp.register_script_message("toggle-shader-menu", function() toggle_shader_menu() end)\nmp.register_script_message("toggle-adv-menu", function() close_track_menu(); toggle_adv_menu() end)',
    ),
]

for label, old, new in patches:
    if old in text:
        text = text.replace(old, new, 1)
    else:
        print(f"  Warning: ModernX patch anchor not found ({label})", file=sys.stderr)

with open(mx_path, "w", encoding="utf-8", newline="\n") as f:
    f.write(text)
PY

# ------------------------------------------------------------------------------
# 3. Install Linux-adapted configs, scripts, theme & uninstaller
# ------------------------------------------------------------------------------
printf "${C_YELLOW}[3/4] Installing mpv-notty configs, theme (%s), and QoL scripts...${C_RESET}\n" "$THEME"

cp -f "$REPO_ROOT/config/VERSION" "$CONFIG_DIR/VERSION"
cp -f "$REPO_ROOT/config/linux/mpv.conf" "$CONFIG_DIR/mpv.conf"
cp -f "$REPO_ROOT/config/linux/input.conf" "$CONFIG_DIR/input.conf"
cp -f "$REPO_ROOT/config/script-opts/"* "$SCRIPT_OPTS_DIR/"
cp -f "$REPO_ROOT/config/scripts/qol.lua" "$SCRIPTS_DIR/qol.lua"
cp -f "$REPO_ROOT/config/tools/sub_helper.py" "$TOOLS_DIR/sub_helper.py"
cp -f "$REPO_ROOT/installer/uninstall.sh" "$INSTALLER_DIR/uninstall.sh"
chmod +x "$INSTALLER_DIR/uninstall.sh"

# Detect best installed Linux UI font (falls back cleanly to sans-serif)
UI_FONT="sans-serif"
SUB_FONT="sans-serif"
if command -v fc-list >/dev/null 2>&1; then
    FONTS_INSTALLED="$(fc-list : family 2>/dev/null || true)"
    for cand in "Inter" "Noto Sans" "DejaVu Sans" "Liberation Sans"; do
        if printf '%s\n' "$FONTS_INSTALLED" | grep -Fxq "$cand"; then
            UI_FONT="$cand"
            SUB_FONT="$cand"
            if [[ "$cand" == "Inter" ]] && fc-list "Inter:style=SemiBold" family 2>/dev/null | grep -Fxq "Inter"; then
                SUB_FONT="Inter SemiBold"
            fi
            break
        fi
    done
fi

# Apply GPU profile, Linux fonts, and selected accent theme
python3 - "$CONFIG_DIR/mpv.conf" "$SCRIPT_OPTS_DIR/modernx.conf" "$GPU_PROFILE" "$UI_FONT" "$SUB_FONT" "$THEME" <<'PY'
import re, sys

mpv_conf, mx_conf, gpu, ui_font, sub_font, theme = sys.argv[1:7]

with open(mpv_conf, "r", encoding="utf-8") as f:
    mc = f.read()

mc = re.sub(r'^osd-font=.*$', f'osd-font="{ui_font}"', mc, flags=re.MULTILINE)
mc = re.sub(r'^sub-font=.*$', f'sub-font="{sub_font}"', mc, flags=re.MULTILINE)
if gpu == "dedicated":
    mc = mc.replace("vo=gpu-next\n", "vo=gpu-next\nprofile=high-quality\n", 1)

with open(mpv_conf, "w", encoding="utf-8", newline="\n") as f:
    f.write(mc)

palettes = {
    "amber": {
        "seekbarfg_color": "#F0A538",
        "seekbar_cache_color": "#9E6D25",
        "chapter_marker_color": "#F0A538",
        "chapter_marker_current_color": "#FCE2B8",
        "hover_effect_color": "#F5BE62",
        "window_controls_close_hover": "#E85D4A",
        "window_controls_minmax_hover": "#F5BE62",
        "toast_info_color": "#F0A538",
    },
    "cyan": {
        "seekbarfg_color": "#38BDF8",
        "seekbar_cache_color": "#1D6B8E",
        "chapter_marker_color": "#38BDF8",
        "chapter_marker_current_color": "#BAE6FD",
        "hover_effect_color": "#7DD3FC",
        "window_controls_close_hover": "#F87171",
        "window_controls_minmax_hover": "#7DD3FC",
        "toast_info_color": "#38BDF8",
    },
    "silver": {
        "seekbarfg_color": "#E5E5EA",
        "seekbar_cache_color": "#6E6E78",
        "chapter_marker_color": "#D1D1D6",
        "chapter_marker_current_color": "#FFFFFF",
        "hover_effect_color": "#FFFFFF",
        "window_controls_close_hover": "#E85D4A",
        "window_controls_minmax_hover": "#D1D1D6",
        "toast_info_color": "#E5E5EA",
    },
}

with open(mx_conf, "r", encoding="utf-8") as f:
    mx = f.read()

mx = re.sub(r'^font=.*$', f'font={ui_font}', mx, flags=re.MULTILINE)
if theme in palettes:
    for k, v in palettes[theme].items():
        mx = re.sub(rf'^{re.escape(k)}=.*$', f'{k}={v}', mx, flags=re.MULTILINE)

with open(mx_conf, "w", encoding="utf-8", newline="\n") as f:
    f.write(mx)
PY

# ------------------------------------------------------------------------------
# 4. Check Linux runtime dependencies & print helpful package hints
# ------------------------------------------------------------------------------
printf "${C_YELLOW}[4/4] Checking Linux dependencies...${C_RESET}\n"

MISSING_PACMAN=()
MISSING_APT=()
MISSING_DNF=()

check_bin() {
    local label="$1" bin="$2" p_arch="$3" p_apt="$4" p_dnf="$5"
    if command -v "$bin" >/dev/null 2>&1; then
        printf "  ${C_GREEN}✓${C_RESET} %-28s (%s)\n" "$label" "$bin"
    else
        printf "  ${C_YELLOW}!${C_RESET} %-28s (missing: %s)\n" "$label" "$bin"
        [[ -n "$p_arch" ]] && MISSING_PACMAN+=("$p_arch")
        [[ -n "$p_apt" ]] && MISSING_APT+=("$p_apt")
        [[ -n "$p_dnf" ]] && MISSING_DNF+=("$p_dnf")
    fi
}

check_bin "mpv (required)" "mpv" "mpv" "mpv" "mpv"
check_bin "Python 3 (online subs)" "python3" "python" "python3" "python3"
check_bin "curl (SponsorBlock/updates)" "curl" "curl" "curl" "curl"
check_bin "FFmpeg (MP4/GIF clips)" "ffmpeg" "ffmpeg" "ffmpeg" "ffmpeg"
check_bin "yt-dlp (YouTube/streams)" "yt-dlp" "yt-dlp" "yt-dlp" "yt-dlp"
check_bin "xdg-open (open folders)" "xdg-open" "xdg-utils" "xdg-utils" "xdg-utils"

# Clipboard: Wayland (wl-paste) or X11 (xclip / xsel)
if command -v wl-paste >/dev/null 2>&1; then
    printf "  ${C_GREEN}✓${C_RESET} %-28s (wl-paste)\n" "Clipboard (Ctrl+V)"
elif command -v xclip >/dev/null 2>&1; then
    printf "  ${C_GREEN}✓${C_RESET} %-28s (xclip)\n" "Clipboard (Ctrl+V)"
elif command -v xsel >/dev/null 2>&1; then
    printf "  ${C_GREEN}✓${C_RESET} %-28s (xsel)\n" "Clipboard (Ctrl+V)"
else
    printf "  ${C_YELLOW}!${C_RESET} %-28s (missing: wl-paste or xclip/xsel)\n" "Clipboard (Ctrl+V)"
    if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
        MISSING_PACMAN+=("wl-clipboard")
        MISSING_APT+=("wl-clipboard")
        MISSING_DNF+=("wl-clipboard")
    else
        MISSING_PACMAN+=("xclip")
        MISSING_APT+=("xclip")
        MISSING_DNF+=("xclip")
    fi
fi

# Native file dialogs: kdialog or zenity
if command -v kdialog >/dev/null 2>&1; then
    printf "  ${C_GREEN}✓${C_RESET} %-28s (kdialog)\n" "File dialogs (Ctrl+O)"
elif command -v zenity >/dev/null 2>&1; then
    printf "  ${C_GREEN}✓${C_RESET} %-28s (zenity)\n" "File dialogs (Ctrl+O)"
else
    printf "  ${C_YELLOW}!${C_RESET} %-28s (missing: kdialog or zenity)\n" "File dialogs (Ctrl+O)"
    MISSING_PACMAN+=("kdialog")
    MISSING_APT+=("zenity")
    MISSING_DNF+=("zenity")
fi

if [[ "${#MISSING_PACMAN[@]}" -gt 0 ]]; then
    echo ""
    printf "${C_CYAN}Optional / missing tools can be installed via:${C_RESET}\n"
    if command -v pacman >/dev/null 2>&1; then
        printf "  Arch / CachyOS:  sudo pacman -S %s\n" "${MISSING_PACMAN[*]}"
    elif command -v apt-get >/dev/null 2>&1; then
        printf "  Debian / Ubuntu: sudo apt install %s\n" "${MISSING_APT[*]}"
    elif command -v dnf >/dev/null 2>&1; then
        printf "  Fedora:          sudo dnf install %s\n" "${MISSING_DNF[*]}"
    else
        printf "  Arch / CachyOS:  sudo pacman -S %s\n" "${MISSING_PACMAN[*]}"
        printf "  Debian / Ubuntu: sudo apt install %s\n" "${MISSING_APT[*]}"
        printf "  Fedora:          sudo dnf install %s\n" "${MISSING_DNF[*]}"
    fi
fi

echo ""
printf "${C_GREEN}mpv-notty installed cleanly to: %s${C_RESET}\n" "$CONFIG_DIR"
printf "${C_CYAN}Launch mpv normally and right-click (or press F1) to explore!${C_RESET}\n"
printf "${C_DIM}Uninstall anytime: %s/uninstall.sh${C_RESET}\n" "$INSTALLER_DIR"
echo ""
