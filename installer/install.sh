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
        "CHAR_ADVANCE.inter table",
        r'''    [8250] = 4.7, [8725] = 2.6,
}

-- average latin advance, for codepoints the table does not cover''',
        r'''    [8250] = 4.7, [8725] = 2.6,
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

-- average latin advance, for codepoints the table does not cover''',
    ),
    (
        "font-aware text_width",
        r'''-- width of str in playres units at the given font size
local function text_width(str, fontsize)
    local fs = fontsize or user_opts.time_font_size or ADVANCE_FS
    local total = 0
    for _, code in ipairs(utf8_codepoints(str)) do
        total = total + (MSG_ADVANCE[code] or CHAR_ADVANCE[code] or ADVANCE_FALLBACK)
    end
    return total * (fs / ADVANCE_FS)
end''',
        r'''-- width of str in playres units at the given font size (font-aware for Inter / non-Segoe fonts)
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
end''',
    ),
    (
        "render_toast geometry and screen clamp",
        r'''    local fontsize = tonumber(user_opts.toast_font_size) or 20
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
    if not asset then x1 = x1 - 10 end -- balance the text shift (plain only)''',
        r'''    local fontsize = tonumber(user_opts.toast_font_size) or 20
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
    local x1 = cx + pill_w / 2''',
    ),
    (
        "render_toast bar and left-bar alignment",
        r'''    local function render_toast_bar()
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
    end''',
        r'''    local function render_toast_bar()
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
    end''',
    ),
    (
        "track_menu_geometry padding and scrollbar gap",
        r'''    local pad_x, pad_y = 12, 8
    local header_h = fontsize * 1.2
    local total = #m.items
    local visible = math.min(total, max_rows)
    local scrollable = total > max_rows
    -- >>> CUSTOM Desuka <<<
    -- Scrollbar air: rows end sb_gap before the bar, the bar sits sb_right
    -- from the right edge (mirrors the rows' left inset), and the first
    -- row clears the header separator by top_gap.
    local sb_w, sb_right, sb_gap, top_gap = 6, 3, 0, 6''',
        r'''    local pad_x, pad_y = 14, 8
    local header_h = fontsize * 1.2
    local total = #m.items
    local visible = math.min(total, max_rows)
    local scrollable = total > max_rows
    -- >>> CUSTOM Desuka <<<
    -- Scrollbar air: rows end sb_gap before the bar, the bar sits sb_right
    -- from the right edge (mirrors the rows' left inset), and the first
    -- row clears the header separator by top_gap.
    local sb_w, sb_right, sb_gap, top_gap = 6, 3, 4, 6''',
    ),
    (
        "adv_menu_geometry padding and scrollbar gap",
        r'''    local pad_x, pad_y = 12, 8
    local header_h = fontsize * 1.2
    local total = #m.items
    local visible = math.min(total, max_rows)
    local scrollable = total > max_rows
    local sb_w, sb_right, sb_gap, top_gap = 6, 3, 0, 6''',
        r'''    local pad_x, pad_y = 14, 8
    local header_h = fontsize * 1.2
    local total = #m.items
    local visible = math.min(total, max_rows)
    local scrollable = total > max_rows
    local sb_w, sb_right, sb_gap, top_gap = 6, 3, 4, 6''',
    ),
    (
        "strip #@state tags",
        'local menupath = rest:sub(mi + 6):match("^%s*(.-)%s*$")',
        'local menupath = rest:sub(mi + 6):gsub("%s*#.*$", ""):match("^%s*(.-)%s*$")',
    ),
    (
        "screenshot button hook",
        '''    ne.eventresponder["mbtn_left_up"] = function()
        mp.commandv("script-message-to", "custom_screenshot_folder", "custom_screenshot_folder-shot", user_opts.screenshot_flag) -- >>> EDIT Desuka <<< -- numbered via script, never collides
    end''',
        '''    ne.eventresponder["mbtn_left_up"] = function()
        mp.commandv("script-binding", "qol/screenshot")
    end
    ne.eventresponder["mbtn_right_up"] = function()
        mp.commandv("script-binding", "qol/screenshot-video")
    end''',
    ),
    (
        "clean adv_menu_overrides",
        r'''function adv_menu_overrides()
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
end''',
        r'''function adv_menu_overrides()
    -- Optional presentation overrides: menupath -> { key, cmd }.
    -- Kept empty for native mpv-notty input.conf menus.
    return {}
end''',
    ),
    (
        "adv_menu live state pills and submenu badges",
        r'''function adv_menu_level(node, parent_name, header)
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
end''',
        r'''function adv_menu_item_state(cmd)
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
end''',
    ),
    (
        "render_adv_menu_one state badges",
        r'''                local style = "{\\blur0\\bord0\\1c&HFFFFFF&\\fs" .. g.fontsize .. "\\fn" .. user_opts.font .. "\\alpha&H" .. fa .. "&}"
                local tx = g.x0 + g.pad_x
                local ty = (r.y0 + r.y1) / 2 + dy
                local avail = r.x1 - tx - 4
                ass:new_event()
                ass:pos(tx, ty)
                ass:an(4)
                ass:append(style)
                ass:append(track_menu_fit(item.label, avail, g.fontsize))''',
        r'''                local tx = g.x0 + g.pad_x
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
                end''',
    ),
    (
        "shader_state qol mode readout",
        r'''function shader_state()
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
    if set["Anime4K_Upscale_CNN_x2_M.glsl"] then''',
        r'''function shader_state()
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
    if not a4k and set["Anime4K_Upscale_CNN_x2_M.glsl"] then''',
    ),
    (
        "shader_state custom fallback guard",
        r'''    elseif next(set) ~= nil then
        for base in pairs(set) do
            if base:match("^Anime4K_") then
                a4k = "Anime4K custom" -- partial Anime4K chain (other shaders stay unreported)
                break
            end
        end
    end''',
        r'''    elseif not a4k and next(set) ~= nil then
        for base in pairs(set) do
            if base:match("^Anime4K_") then
                a4k = "Anime4K custom" -- partial Anime4K chain (other shaders stay unreported)
                break
            end
        end
    end''',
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
