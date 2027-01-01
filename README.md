# mpv-notty

[![Release](https://img.shields.io/github/v/release/Venkateswara-Sahu/mpv-notty?style=flat-square&color=555555)](https://github.com/Venkateswara-Sahu/mpv-notty/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/Venkateswara-Sahu/mpv-notty/ci.yml?style=flat-square&label=CI)](https://github.com/Venkateswara-Sahu/mpv-notty/actions/workflows/ci.yml)
[![Platform](https://img.shields.io/badge/Platform-Windows%2010%2F11%20%7C%20Linux-1f6feb?style=flat-square)](docs/SETUP.md)
[![Zero Binaries](https://img.shields.io/badge/Zero%20Binaries-Source%20Only-2ea043?style=flat-square)](#install)
[![License: MIT](https://img.shields.io/github/license/Venkateswara-Sahu/mpv-notty?style=flat-square)](LICENSE)

A lightweight, ready-to-use **mpv** config for **Windows 10/11 & Linux (Wayland / X11)** — built for movies, anime, and ad-free YouTube on laptops and desktops.

[Features](#features) · [Install](#install) · [Shortcuts](#shortcuts) · [Repo Layout](#repo-layout) · [Full Setup Guide](docs/SETUP.md)

> **v2.1.4:** Clickable Skip Intro / Credits button with OP/ED seekbar markers, `Ctrl+F` subtitle dialogue search, smart subtitle auto-selection, hold `Space` for `2.0×` speed, `Alt+C` black-bar autocrop, 5 audio presets, lossless `<1s` clip export, `.zip` subtitle loading, sleep timer, and auto-detect anime shaders — built on v2.0.0's modular ModernX UI, `Ctrl+K` Command Palette, and stay-open menus.

<p align="center">
  <img src="assets/player.png" alt="mpv-notty playback UI" width="880" />
</p>

<p align="center">
  <img src="assets/menu.png" alt="Subtitles menu with toggles and inline controls" width="435" />
  <img src="assets/palette.png" alt="Command Palette (Ctrl+K)" width="435" />
</p>

<p align="center">
  <img src="assets/subtitles.png" alt="Online Subtitles search modal" width="435" />
  <img src="assets/shaders.png" alt="Anime4K shader menu" width="435" />
</p>

---

## Features

### Player & Interface
- **Clean Dark UI:** Minimal dark theme by default (plus optional accent presets and Matugen/Pywal wallpaper syncing in [themes/README.md](themes/README.md)), hover seekbar thumbnails, raised subtitles when the OSC is visible, clickable **Skip Intro / Credits** button with OP/ED chapter markers, and an A–B loop indicator on the seekbar.
- **Command Palette (`Ctrl+K` or right-click `☰`):** Searchable modal for actions, settings, toggles, and shortcuts.
- **Stay-Open Menus & Inline Controls:** Keyboard-navigable `☰` menu with live toggles, radio options, and inline `−` / `+` controls for subtitle size, subtitle sync, and picture adjustments (supports mouse wheel, `Shift+click` big step, and click-to-reset). Paired with a native Windows 11 right-click menu on Windows, and `kdialog`/`zenity` dialogs + Wayland/X11 clipboard on Linux.
- **Track & Shader Popovers:** Subtitle and audio pickers with country flags (supporting 3-letter MKV language tags), quick online subtitle actions directly inside the CC menu, and a 1-click Anime4K popover with optional **Auto-Detect Anime** (right-click the shader icon to cycle modes).
- **Clean Titles:** Strips torrent, release, and streaming-site junk from filenames on screen and in watch history.

### Subtitles
- **Smart Auto-Selection & Offline `Subs/` / `.zip` Loading:** Automatically picks full dialogue tracks over `Signs & Songs`, `Forced`, or `Commentary` tracks, and loads subtitles from torrent `Subs/` folders or `.zip` archives based on your `slang` without cross-matching unrelated movies.
- **Dialogue Search (`Ctrl+F`):** Search lines in the active subtitle track (`.srt`, `.vtt`, `.ass`/`.ssa`, or embedded tracks via FFmpeg) and jump directly to that timestamp.
- **Keyless Online Search (`Ctrl+Shift+S`):** Searches OpenSubtitles (exact file hash + title/folder fallback) and Cinemeta/OSv3 with no API key or account needed (optional `SUBDL_API_KEY` supported). Switch languages, edit the search title, and click results to preview them live.
- **Sync & Memory:** Remembers loaded subtitles and sync offsets per video (`z`/`x` ±0.1s, `Alt+z`/`Alt+x` ±1.0s, `Shift+Z` reset), with optional one-click audio alignment via `ffsubsync` or `alass`.

### Playback, YouTube & Tools
- **Laptop & Desktop Tuning:** `vo=gpu-next` + `hwdec=auto-safe`, iGPU-friendly frame pacing (with 24fps interpolation on dedicated GPU installs), HDR→SDR tone-mapping, automatic `[4K-Safe]` profile that disables heavy shaders on 1440p/4K video, and optional **Anime4K v4 Fast** (`Ctrl+1` / `Ctrl+2` / `Ctrl+0`, or **Auto-Detect Anime** in the shader menu).
- **Ad-Free YouTube (`Ctrl+V` & `Alt+Q`):** SponsorBlock seekbar highlights and auto-skip, plus in-player stream quality switching (`Alt+Q` or click the Video icon).
- **Playback Controls & Navigation:** Hold `Space` for `2.0×` speed, `Alt+C` black-bar autocrop, smart intro/credits skip (`k`), 5 audio presets (`n`: Default, 5.1→2.0 Downmix, Headphone, Night, Dialogue), Sleep Timer with 5-second volume fade-out (`Playback → Sleep Timer...`), undo/redo seek (`Ctrl+Z`/`Ctrl+Y`), and auto-pause on minimize.
- **Resume, History & Bookmarks:** Saves playback position on quit, plus **Recently Watched (`h`)** with progress bars, **Scene Bookmarks (`b` / `Shift+B`)** with inline delete, and **Folder Browser (`Shift+P`)**.
- **Single-Instance Launchers:** Native C# launcher on Windows and Unix-socket launcher (`mpv-notty`) on Linux (`--new-window` opens a second window).
- **Screenshots, Clips & Discord RPC:** Series/season-organized screenshots (`s` / `Shift+S`), FFmpeg MP4/GIF clip export from A–B loop (`l`) using fast lossless stream-copy (`-c copy`) when `Burn Subtitles` is off, and optional Discord Rich Presence (OFF by default).
- **Safe Updaters:** Both `install.sh --update` (Linux) and `update-mpv.ps1` (Windows) update scripts while keeping your `mpv.conf`, `modernx.conf`, themes, watch history, bookmarks, and preferences untouched.

---

## Install

### Windows 10/11

```powershell
git clone https://github.com/Venkateswara-Sahu/mpv-notty.git
cd mpv-notty
powershell -ExecutionPolicy Bypass -File .\installer\install.ps1
```

Pick one of 3 modes (no Administrator privileges required):
1. **Portable** (`-Mode Portable`) — isolated in `portable_config\`; zero Registry, `PATH`, or Start Menu changes.
2. **Standard** *(Default)* — installs to `LocalAppData` + Start Menu, leaves your default player untouched, and backs up any existing `%APPDATA%\mpv`.
3. **Default Video Player** (`-Mode DefaultPlayer`) — opt-in `HKCU` video format registration + opens Windows Default Apps.

**Uninstall:**
```powershell
powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Programs\mpv\installer\uninstall.ps1"
```

### Linux (Wayland & X11)

**One-line install:**
```bash
curl -fsSL https://raw.githubusercontent.com/Venkateswara-Sahu/mpv-notty/main/installer/install.sh | bash
```

**Or clone and pass options:**
```bash
git clone https://github.com/Venkateswara-Sahu/mpv-notty.git
cd mpv-notty
./installer/install.sh --yes --mode full --gpu laptop --theme platinum
```

**Safe update** *(keeps your `mpv.conf`, `modernx.conf`, themes, watch history & prefs)*:
```bash
curl -fsSL https://raw.githubusercontent.com/Venkateswara-Sahu/mpv-notty/main/installer/install.sh | bash -s -- --update
```

- Installs to `${XDG_CONFIG_HOME:-~/.config}/mpv` and `~/.local/bin/mpv-notty` (no root required) and backs up any existing config.
- **Options:** `--mode full|minimal`, `--gpu laptop|dedicated`, `--theme platinum|amber|cyan|crimson`.

**Uninstall:**
```bash
~/.config/mpv/installer/uninstall.sh
```

See **[docs/SETUP.md](docs/SETUP.md)** for optional tools (`Python 3`, `FFmpeg`, `yt-dlp`, `wl-clipboard`/`xclip`, `kdialog`/`zenity`), language settings, HDR monitors, and troubleshooting.

---

## Shortcuts

Press **`F1`** inside mpv anytime for the full searchable list.

| Key | Action |
|---|---|
| `Space` | Tap: Play / Pause · Hold: `2.0×` speed |
| `Ctrl+K` / `Right-Click ☰` | Command Palette |
| `Right-Click` | Windows 11 menu *(Windows)* / ModernX `☰` menu *(Linux)* |
| `F1` | Keyboard shortcuts list |
| `Ctrl+O` / `Ctrl+V` | Open file / Open URL from clipboard |
| `Alt+Q` | Switch stream quality |
| `Shift+P` / `h` | Folder browser / Recently watched |
| `Ctrl+F` | Search subtitle dialogue and jump to line |
| `Ctrl+Shift+S` / `Ctrl+Shift+O` | Search subtitles online / Load subtitle file |
| `z` / `x` / `Shift+Z` | Subtitle sync ±0.1s (`Alt+z`/`Alt+x` ±1.0s) / reset |
| `Ctrl+Z` / `Ctrl+Y` | Undo / Redo seek |
| `k` | Skip Intro / Credits *(or +85s fallback)* |
| `Alt+C` | Autocrop black bars |
| `n` | Cycle audio presets (Default / Downmix / Headphone / Night / Dialogue) |
| `Ctrl+1` / `Ctrl+2` / `Ctrl+0` | Anime4K Crisp / Soft / Off |
| `d` | Toggle debanding |
| `b` / `Shift+B` | Save bookmark / Jump to or delete bookmarks |
| `s` / `Shift+S` | Screenshot (with / without subtitles) |
| `l` | Set A–B loop (then `Capture → Export MP4 / GIF`) |

---

## Repo Layout

```text
mpv-notty/
├── assets/                 # README screenshots
├── config/
│   ├── linux/              # Linux mpv.conf & input.conf
│   ├── script-opts/        # modernx.conf, thumbfast.conf, autoload.conf, select.conf
│   ├── scripts/
│   │   ├── modernx/        # Self-contained ModernX UI (main.lua, menu_ext.lua, picker.lua)
│   │   └── qol.lua         # Cross-platform QoL script
│   ├── tools/              # sub_helper.py (keyless online subtitle helper)
│   └── ...                 # Windows mpv.conf, input.conf, VERSION
├── installer/              # Windows (.ps1) & Linux (.sh) installers, updaters & uninstallers
├── launcher/               # Single-instance launchers (Windows C# & Linux bash)
├── themes/                 # Accent presets & Matugen/Pywal guide
└── docs/                   # Setup, languages, GPU/HDR & troubleshooting
```

---

## Credits & License

Original configs, scripts, launchers, and installers are MIT licensed ([LICENSE](LICENSE)).
Upstream projects downloaded during install remain under their own licenses — see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
