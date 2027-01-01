#!/usr/bin/env bash
# ==============================================================================
# install.sh — mpv-notty installer & safe updater for Linux (Wayland & X11)
#   Zero binaries committed to git: fetches pinned official upstream assets
#   (flag-assets + Fluent icons, thumbfast, autoload, Anime4K Fast v4), installs
#   mpv-notty's modular ModernX UI (main.lua + menu_ext.lua + picker.lua) cleanly
#   into ${XDG_CONFIG_HOME:-~/.config}/mpv + ~/.local/bin/mpv-notty.
#
#   Supports both cloned repos AND standalone one-line `curl | bash` installs.
# ==============================================================================
set -euo pipefail

NOTTY_REPO="Venkateswara-Sahu/mpv-notty"
NOTTY_REF="main"

# Pinned upstream commit SHAs (verified in CI across all installers)
DESUKA_COMMIT="46cc91932dbbd7e18f8ba2509f12d858802ebb22"
THUMBFAST_COMMIT="330d25ff55c749046051370a2afe5cd045e8f9fe"
AUTOLOAD_COMMIT="af4a2cd74959d5f734f3d772dae7362c661cf740"

CONFIG_ROOT="${XDG_CONFIG_HOME:-$HOME/.config}"
CONFIG_DIR="$CONFIG_ROOT/mpv"
BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
APPS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"

MODE=""
GPU_PROFILE=""
THEME=""
ASSUME_YES=0
UPDATE_ONLY=0
NO_LAUNCHER=0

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
   or: curl -fsSL https://raw.githubusercontent.com/Venkateswara-Sahu/mpv-notty/main/installer/install.sh | bash -s -- [OPTIONS]

Options:
  -y, --yes                       Non-interactive install (accept defaults for unset options)
  -u, --update                    Safe update mode: refreshes scripts, ModernX UI, input.conf & launcher
                                  while preserving your mpv.conf, modernx.conf, themes, prefs & history
  --mode <full|minimal>           full (default): UI + scripts + Anime4K v4 Fast shaders
                                  minimal: UI + scripts (skip Anime4K shaders)
  --gpu <laptop|dedicated>        laptop (default): cool, quiet, 4K-safe
                                  dedicated: enables profile=high-quality in mpv.conf
  --theme <platinum|amber|cyan|crimson>
                                  Accent palette for ModernX (default: platinum)
  --ref <branch-or-tag>           Git ref to download when running via curl | bash (default: main)
  --no-launcher                   Skip installing ~/.local/bin/mpv-notty & desktop entry
  -h, --help                      Show this help message

Environment:
  XDG_CONFIG_HOME                 Install target root (default: $HOME/.config -> ~/.config/mpv)
  XDG_BIN_HOME                    Launcher target directory (default: $HOME/.local/bin)
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -y|--yes)
            ASSUME_YES=1
            shift
            ;;
        -u|--update)
            UPDATE_ONLY=1
            ASSUME_YES=1
            shift
            ;;
        --no-launcher)
            NO_LAUNCHER=1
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
            [[ $# -ge 2 ]] || { echo "Error: --theme requires a value (platinum|amber|cyan|crimson)" >&2; exit 1; }
            THEME="$(echo "$2" | tr '[:upper:]' '[:lower:]')"
            shift 2
            ;;
        --theme=*)
            THEME="$(echo "${1#*=}" | tr '[:upper:]' '[:lower:]')"
            shift
            ;;
        --ref)
            [[ $# -ge 2 ]] || { echo "Error: --ref requires a branch or tag" >&2; exit 1; }
            NOTTY_REF="$2"
            shift 2
            ;;
        --ref=*)
            NOTTY_REF="${1#*=}"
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
if [[ "$THEME" == "silver" ]]; then THEME="platinum"; fi
if [[ -n "$THEME" && "$THEME" != "platinum" && "$THEME" != "amber" && "$THEME" != "cyan" && "$THEME" != "crimson" ]]; then
    echo "Error: Invalid --theme '$THEME' (expected: platinum, amber, cyan, or crimson)" >&2
    exit 1
fi

echo ""
printf "${C_RED}  ==========================================${C_RESET}\n"
if [[ "$UPDATE_ONLY" -eq 1 ]]; then
    printf "${C_BOLD}    mpv-notty  |  Linux Safe Updater${C_RESET}\n"
else
    printf "${C_BOLD}    mpv-notty  |  Linux Setup (Wayland & X11)${C_RESET}\n"
fi
printf "${C_RED}  ==========================================${C_RESET}\n"
echo ""

# Check required installer tools
for req in curl python3 tar; do
    if ! command -v "$req" >/dev/null 2>&1; then
        printf "${C_RED}Error: '%s' is required to run this installer.${C_RESET}\n" "$req" >&2
        echo "Install it via your package manager:" >&2
        echo "  Arch / CachyOS: sudo pacman -S curl python tar" >&2
        echo "  Debian / Ubuntu: sudo apt install curl python3 tar" >&2
        echo "  Fedora: sudo dnf install curl python3 tar" >&2
        exit 1
    fi
done

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mpv_notty_dl.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

# Locate repo root — or self-bootstrap via GitHub tarball when run via `curl | bash`
REPO_ROOT=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
    SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
    CAND_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
    if [[ -f "$CAND_ROOT/config/VERSION" && -f "$CAND_ROOT/config/scripts/modernx/main.lua" ]]; then
        REPO_ROOT="$CAND_ROOT"
    fi
fi

if [[ -z "$REPO_ROOT" ]]; then
    printf "${C_CYAN}Bootstrapping mpv-notty (%s) from GitHub...${C_RESET}\n" "$NOTTY_REF"
    TAR_URL="https://github.com/$NOTTY_REPO/archive/$NOTTY_REF.tar.gz"
    curl -fsSL -o "$TMP_DIR/mpv-notty.tar.gz" "$TAR_URL"
    mkdir -p "$TMP_DIR/src"
    tar -xzf "$TMP_DIR/mpv-notty.tar.gz" -C "$TMP_DIR/src" --strip-components=1
    REPO_ROOT="$TMP_DIR/src"
fi

# Interactive prompts (skipped if --yes, --update, or stdin is not a TTY)
INTERACTIVE=0
if [[ "$ASSUME_YES" -eq 0 && -t 0 ]]; then
    INTERACTIVE=1
fi

if [[ "$UPDATE_ONLY" -eq 1 ]]; then
    if [[ -z "$MODE" ]]; then
        if [[ -d "$CONFIG_DIR/shaders" && -n "$(ls -A "$CONFIG_DIR/shaders" 2>/dev/null)" ]]; then
            MODE="full"
        else
            MODE="minimal"
        fi
    fi
    GPU_PROFILE="${GPU_PROFILE:-laptop}"
    THEME="${THEME:-platinum}"
else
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
            echo "  [1] Studio Obsidian & Platinum (Default — neutral luminous silver)"
            echo "  [2] Studio Amber               (Warm golden-amber)"
            echo "  [3] Slate Cyan                 (Cool minimalist teal-cyan)"
            echo "  [4] Cinema Crimson             (Warm cinema vermilion)"
            printf "Enter 1, 2, 3, or 4 [default: 1]: "
            read -r tpick || tpick=""
            case "$tpick" in
                2) THEME="amber" ;;
                3) THEME="cyan" ;;
                4) THEME="crimson" ;;
                *) THEME="platinum" ;;
            esac
        else
            THEME="platinum"
        fi
    fi
fi

if [[ "$UPDATE_ONLY" -eq 1 ]]; then
    printf "${C_DIM}Target: %s | Mode: safe update (preserves mpv.conf & modernx.conf)${C_RESET}\n" "$CONFIG_DIR"
else
    printf "${C_DIM}Target: %s | Mode: %s | GPU: %s | Theme: %s${C_RESET}\n" "$CONFIG_DIR" "$MODE" "$GPU_PROFILE" "$THEME"
fi

SCRIPTS_DIR="$CONFIG_DIR/scripts"
SCRIPT_OPTS_DIR="$CONFIG_DIR/script-opts"
SHADERS_DIR="$CONFIG_DIR/shaders"
FONTS_DIR="$CONFIG_DIR/fonts"
TOOLS_DIR="$CONFIG_DIR/tools"
INSTALLER_DIR="$CONFIG_DIR/installer"

# Preserve existing config cleanly with distinct backup names:
# - Pre-existing non-notty config -> mpv-backup-before-notty-<stamp> (restored by uninstall.sh)
# - Existing mpv-notty config       -> mpv-notty-backup-<stamp> (never shadows pre-notty backup!)
if [[ -d "$CONFIG_DIR" ]] && [[ -n "$(ls -A "$CONFIG_DIR" 2>/dev/null)" ]]; then
    STAMP="$(date +%Y%m%d-%H%M%S)"
    if [[ -f "$CONFIG_DIR/VERSION" || -f "$CONFIG_DIR/scripts/qol.lua" ]]; then
        BACKUP_DIR="$CONFIG_ROOT/mpv-notty-backup-$STAMP"
        [[ -e "$BACKUP_DIR" ]] && BACKUP_DIR="${BACKUP_DIR}-$$"
        cp -a "$CONFIG_DIR" "$BACKUP_DIR"
        echo ""
        printf "${C_CYAN}Backed up your existing mpv-notty config to: %s${C_RESET}\n" "$BACKUP_DIR"
        if [[ "$UPDATE_ONLY" -eq 1 ]]; then
            printf "${C_DIM}(Your mpv.conf, modernx.conf, themes, watch history, bookmarks & prefs will stay intact.)${C_RESET}\n"
        else
            printf "${C_DIM}(Existing watch history, bookmarks & preferences will be preserved.)${C_RESET}\n"
        fi
    else
        BACKUP_DIR="$CONFIG_ROOT/mpv-backup-before-notty-$STAMP"
        [[ -e "$BACKUP_DIR" ]] && BACKUP_DIR="${BACKUP_DIR}-$$"
        mv "$CONFIG_DIR" "$BACKUP_DIR"
        echo ""
        printf "${C_CYAN}Backed up your existing mpv config to: %s${C_RESET}\n" "$BACKUP_DIR"
        printf "${C_DIM}(Running uninstall.sh will offer to restore it automatically.)${C_RESET}\n"
    fi
fi

mkdir -p "$CONFIG_DIR" "$SCRIPTS_DIR" "$SCRIPT_OPTS_DIR" "$SHADERS_DIR" "$FONTS_DIR" "$TOOLS_DIR" "$INSTALLER_DIR"

# ------------------------------------------------------------------------------
# 1. Download pinned upstream scripts, UI, icons & Anime4K v4 Fast shaders
# ------------------------------------------------------------------------------
echo ""
if [[ "$MODE" == "full" ]]; then
    printf "${C_YELLOW}[1/4] Downloading pinned ModernX UI, thumbfast, autoload & Anime4K v4 Fast shaders...${C_RESET}\n"
else
    printf "${C_YELLOW}[1/4] Downloading pinned ModernX UI, thumbfast & autoload...${C_RESET}\n"
fi

DESUKA_BASE="https://raw.githubusercontent.com/AlwaysBorderRadius/mpv-desuka/$DESUKA_COMMIT/portable_config"
curl -fsSL -o "$SCRIPTS_DIR/flag-assets.lua" "$DESUKA_BASE/scripts/flag-assets.lua"
curl -fsSL -o "$FONTS_DIR/fluent-system-icons.ttf" "$DESUKA_BASE/fonts/fluent-system-icons.ttf"

curl -fsSL -o "$SCRIPTS_DIR/thumbfast.lua" "https://raw.githubusercontent.com/po5/thumbfast/$THUMBFAST_COMMIT/thumbfast.lua"
curl -fsSL -o "$SCRIPTS_DIR/autoload.lua" "https://raw.githubusercontent.com/mpv-player/mpv/$AUTOLOAD_COMMIT/TOOLS/lua/autoload.lua"

if [[ "$MODE" == "full" ]] && [[ "$UPDATE_ONLY" -eq 0 || ! -f "$SHADERS_DIR/Anime4K_Upscale_CNN_x2_M.glsl" ]]; then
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
# 2. Install modular mpv-notty ModernX UI (main.lua + menu_ext.lua + picker.lua)
# ------------------------------------------------------------------------------
printf "${C_YELLOW}[2/4] Installing modular ModernX UI (stay-open menus, inline steppers & glass picker)...${C_RESET}\n"
rm -f "$SCRIPTS_DIR/modernx.lua"
mkdir -p "$SCRIPTS_DIR/modernx"
cp -f "$REPO_ROOT/config/scripts/modernx/main.lua" "$SCRIPTS_DIR/modernx/main.lua"
cp -f "$REPO_ROOT/config/scripts/modernx/menu_ext.lua" "$SCRIPTS_DIR/modernx/menu_ext.lua"
cp -f "$REPO_ROOT/config/scripts/modernx/picker.lua" "$SCRIPTS_DIR/modernx/picker.lua"

# ------------------------------------------------------------------------------
# 3. Install Linux-adapted configs, scripts, single-instance launcher & uninstaller
# ------------------------------------------------------------------------------
if [[ "$UPDATE_ONLY" -eq 1 ]]; then
    printf "${C_YELLOW}[3/4] Updating managed scripts, input.conf & launcher (keeping your mpv.conf & modernx.conf)...${C_RESET}\n"
else
    printf "${C_YELLOW}[3/4] Installing mpv-notty configs, theme (%s), QoL scripts & launcher...${C_RESET}\n" "$THEME"
fi

cp -f "$REPO_ROOT/config/VERSION" "$CONFIG_DIR/VERSION"
cp -f "$REPO_ROOT/config/linux/input.conf" "$CONFIG_DIR/input.conf"
cp -f "$REPO_ROOT/config/scripts/qol.lua" "$SCRIPTS_DIR/qol.lua"
cp -f "$REPO_ROOT/config/tools/sub_helper.py" "$TOOLS_DIR/sub_helper.py"
cp -f "$REPO_ROOT/config/script-opts/autoload.conf" "$SCRIPT_OPTS_DIR/autoload.conf"
cp -f "$REPO_ROOT/config/script-opts/select.conf" "$SCRIPT_OPTS_DIR/select.conf"
cp -f "$REPO_ROOT/config/script-opts/thumbfast.conf" "$SCRIPT_OPTS_DIR/thumbfast.conf"
cp -f "$REPO_ROOT/installer/uninstall.sh" "$INSTALLER_DIR/uninstall.sh"
chmod +x "$INSTALLER_DIR/uninstall.sh"

if [[ "$UPDATE_ONLY" -eq 0 || ! -f "$CONFIG_DIR/mpv.conf" ]]; then
    cp -f "$REPO_ROOT/config/linux/mpv.conf" "$CONFIG_DIR/mpv.conf"
fi
if [[ "$UPDATE_ONLY" -eq 0 || ! -f "$SCRIPT_OPTS_DIR/modernx.conf" ]]; then
    cp -f "$REPO_ROOT/config/script-opts/modernx.conf" "$SCRIPT_OPTS_DIR/modernx.conf"
fi

if [[ "$UPDATE_ONLY" -eq 0 ]]; then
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
    mc = re.sub(r'^video-sync=audio$', 'video-sync=display-resample', mc, count=1, flags=re.MULTILINE)
    mc = re.sub(r'^interpolation=no$', 'interpolation=yes\ntscale=oversample', mc, count=1, flags=re.MULTILINE)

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
    "crimson": {
        "seekbarfg_color": "#E05252",
        "seekbar_cache_color": "#8E3A3A",
        "chapter_marker_color": "#E05252",
        "chapter_marker_current_color": "#FCA5A5",
        "hover_effect_color": "#F87171",
        "window_controls_close_hover": "#F87171",
        "window_controls_minmax_hover": "#FCA5A5",
        "toast_info_color": "#E05252",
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
fi

# Install single-instance Linux launcher + desktop entry
if [[ "$NO_LAUNCHER" -eq 0 && -f "$REPO_ROOT/launcher/mpv-notty" ]]; then
    mkdir -p "$BIN_DIR" "$APPS_DIR"
    cp -f "$REPO_ROOT/launcher/mpv-notty" "$BIN_DIR/mpv-notty"
    chmod +x "$BIN_DIR/mpv-notty"
    cat > "$APPS_DIR/mpv-notty.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=mpv (Single Instance)
GenericName=Media Player
Comment=Launch mpv-notty reusing an existing window
TryExec=$BIN_DIR/mpv-notty
Exec=$BIN_DIR/mpv-notty -- %U
Icon=mpv
Terminal=false
Categories=AudioVideo;Audio;Video;Player;TV;
MimeType=video/mp4;video/x-matroska;video/webm;video/x-msvideo;video/quicktime;video/mpeg;video/ogg;audio/mpeg;audio/flac;audio/ogg;audio/mp4;
StartupWMClass=mpv
EOF
fi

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
if [[ "$UPDATE_ONLY" -eq 1 ]]; then
    printf "${C_GREEN}mpv-notty updated cleanly in: %s${C_RESET}\n" "$CONFIG_DIR"
else
    printf "${C_GREEN}mpv-notty installed cleanly to: %s${C_RESET}\n" "$CONFIG_DIR"
fi
if [[ "$NO_LAUNCHER" -eq 0 ]]; then
    printf "${C_DIM}Single-instance launcher: %s/mpv-notty (pass --new-window for a second window)${C_RESET}\n" "$BIN_DIR"
fi
printf "${C_CYAN}Launch mpv normally and right-click (or press F1) to explore!${C_RESET}\n"
printf "${C_DIM}Uninstall anytime: %s/uninstall.sh${C_RESET}\n" "$INSTALLER_DIR"
echo ""
