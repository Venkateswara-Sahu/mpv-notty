#!/usr/bin/env bash
# ==============================================================================
# uninstall.sh — Cleanly removes mpv-notty on Linux and offers to restore the
# latest automatic pre-notty config backup if present.
# ==============================================================================
set -euo pipefail

CONFIG_ROOT="${XDG_CONFIG_HOME:-$HOME/.config}"
CONFIG_DIR="$CONFIG_ROOT/mpv"
BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
APPS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"

ASSUME_YES=0
RESTORE_MODE="ask" # ask | yes | no

if [[ -t 1 ]]; then
    C_GREEN='\033[0;32m'
    C_YELLOW='\033[0;33m'
    C_CYAN='\033[0;36m'
    C_DIM='\033[2m'
    C_RESET='\033[0m'
else
    C_GREEN='' C_YELLOW='' C_CYAN='' C_DIM='' C_RESET=''
fi

usage() {
    cat <<'EOF'
Usage: ./installer/uninstall.sh [OPTIONS]

Options:
  -y, --yes         Non-interactive uninstall (restores latest backup if present, otherwise removes config)
  --restore         Automatically restore the latest backup without prompting
  --no-restore      Do not restore backups; only remove mpv-notty config
  -h, --help        Show this help message

Environment:
  XDG_CONFIG_HOME   Target config root (default: $HOME/.config -> ~/.config/mpv)
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -y|--yes)
            ASSUME_YES=1
            shift
            ;;
        --restore)
            RESTORE_MODE="yes"
            shift
            ;;
        --no-restore)
            RESTORE_MODE="no"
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

echo ""
printf "${C_YELLOW}Uninstalling mpv-notty from %s...${C_RESET}\n" "$CONFIG_DIR"

# Find the most recent pre-notty backup in CONFIG_ROOT
LATEST_BACKUP=""
if [[ -d "$CONFIG_ROOT" ]]; then
    LATEST_BACKUP="$(find "$CONFIG_ROOT" -maxdepth 1 -mindepth 1 -type d -name 'mpv-backup-before-notty-*' 2>/dev/null | sort -r | head -n 1 || true)"
fi

RESTORED=0
if [[ -n "$LATEST_BACKUP" && "$RESTORE_MODE" != "no" ]]; then
    BACKUP_NAME="$(basename "$LATEST_BACKUP")"
    DO_RESTORE=0
    if [[ "$RESTORE_MODE" == "yes" || "$ASSUME_YES" -eq 1 || ! -t 0 ]]; then
        DO_RESTORE=1
    else
        printf "Found previous mpv config backup (%s). Restore it? [Y/n]: " "$BACKUP_NAME"
        read -r ans || ans=""
        if [[ ! "$ans" =~ ^[Nn] ]]; then
            DO_RESTORE=1
        fi
    fi

    if [[ "$DO_RESTORE" -eq 1 ]]; then
        rm -rf "$CONFIG_DIR"
        mv "$LATEST_BACKUP" "$CONFIG_DIR"
        printf "  ${C_GREEN}Restored previous mpv config to %s${C_RESET}\n" "$CONFIG_DIR"
        RESTORED=1
    fi
fi

if [[ "$RESTORED" -eq 0 && -d "$CONFIG_DIR" ]]; then
    DO_REMOVE=0
    if [[ "$ASSUME_YES" -eq 1 || ! -t 0 ]]; then
        DO_REMOVE=1
    else
        printf "Remove mpv-notty config & watch history in %s? [y/N]: " "$CONFIG_DIR"
        read -r ans || ans=""
        if [[ "$ans" =~ ^[Yy] ]]; then
            DO_REMOVE=1
        fi
    fi

    if [[ "$DO_REMOVE" -eq 1 ]]; then
        rm -rf "$CONFIG_DIR"
        printf "  ${C_DIM}Removed %s${C_RESET}\n" "$CONFIG_DIR"
    else
        printf "  ${C_CYAN}Kept your config in %s${C_RESET}\n" "$CONFIG_DIR"
    fi
elif [[ "$RESTORED" -eq 0 ]]; then
    printf "  ${C_DIM}Nothing to remove (%s does not exist).${C_RESET}\n" "$CONFIG_DIR"
fi

# Remove single-instance launcher and desktop entry if installed
if [[ -f "$BIN_DIR/mpv-notty" ]]; then
    rm -f "$BIN_DIR/mpv-notty"
    printf "  ${C_DIM}Removed launcher %s/mpv-notty${C_RESET}\n" "$BIN_DIR"
fi
if [[ -f "$APPS_DIR/mpv-notty.desktop" ]]; then
    rm -f "$APPS_DIR/mpv-notty.desktop"
    printf "  ${C_DIM}Removed desktop entry %s/mpv-notty.desktop${C_RESET}\n" "$APPS_DIR"
fi

echo ""
printf "${C_GREEN}Uninstall complete.${C_RESET}\n"
echo ""
