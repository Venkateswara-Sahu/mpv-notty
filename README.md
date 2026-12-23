# mpv-notty

[![Release](https://img.shields.io/github/v/release/Venkateswara-Sahu/mpv-notty?style=flat-square&color=E85D4A)](https://github.com/Venkateswara-Sahu/mpv-notty/releases/latest)
[![Platform](https://img.shields.io/badge/Platform-Windows%2010%2F11%20%7C%20Linux-1f6feb?style=flat-square)](docs/SETUP.md)
[![Zero Binaries](https://img.shields.io/badge/Zero%20Binaries-Source%20Only-2ea043?style=flat-square)](#install)
[![License: MIT](https://img.shields.io/github/license/Venkateswara-Sahu/mpv-notty?style=flat-square)](LICENSE)

A lightweight, zero-bloat **mpv** setup for **Windows 10/11 & Linux (Wayland / X11)** — built for anime, movies, and ad-free YouTube on both laptops and desktops.

[Features](#features) · [Install](#install) · [Shortcuts](#shortcuts) · [Repo Layout](#repo-layout) · [Full Setup Guide](docs/SETUP.md)

> **v1.3.0 — Live Menu State & Smart Subtitles:** ModernX's **`☰` menu** now renders live **ON/OFF pills**, **active radio dots**, and **submenu status badges** (`Subtitles`, `Anime4K`, `Preset`, `Speed`, `Picture`) right inside the menu, while online subtitle search adds **streaming-site title cleaning**, **in-player manual title & language overrides**, **instant auto-find on toggle**, and **resilient OpenSubtitles retries** — across both **Windows 10/11 & Linux (Wayland / X11)** with zero binaries in git.

<p align="center">
  <img src="assets/player.png" alt="mpv-notty playback UI with Nocturne Coral theme" width="880" />
</p>

<p align="center">
  <img src="assets/menu.png" alt="mpv-notty in-player keyboard-navigable menu" width="435" />
  <img src="assets/shaders.png" alt="mpv-notty Anime4K shader dropdown" width="435" />
</p>

---

## Features

### UI & Menus
- **Nocturne Coral Theme:** Matte obsidian panels, Cinema Coral (`#E85D4A`) seekbar & vertical volume bar, hover thumbnails, **72 language flags**, and animated toasts. *(3 extra palettes in [themes/README.md](themes/README.md).)*
- **Live Menu Status Pills & Dual Menus:** Arrow-key navigable ModernX **`☰` menu** with live **`● ON` / `○ OFF` pills**, active radio dots (Audio Presets, Anime4K modes, Speed), and right-aligned submenu badges (`Subtitles`, `Anime4K`, `Preset`, `Speed`, `Picture`, live `sub-delay`) — paired with a native **Windows 11 dark-mode right-click menu** + C++ file dialogs (`mpv-menu-plugin`) on Windows, and right-click ModernX **`☰` menu** + native **`kdialog` / `zenity`** file pickers & **Wayland / X11 clipboard** (`wl-paste` / `xclip` / `xsel`) on Linux.
- **Clean On-Screen Titles:** Automatically strips scene, torrent, and streaming-site tags (e.g. `Watch Free ... Full Movies Online HD`, `[YTS]`, `1080p`, `BluRay`) both on-screen and in watch history.

### Subtitles
- **Smart Offline `Subs/` Detection:** Auto-loads subtitles from movie torrent `Subs/` folders, TV pack `Subs/<episode>/` subfolders, and single-movie folders (ranked by your `slang`, non-SDH first) without ever cross-matching different movies in shared `Videos` or `Downloads` folders.
- **Keyless Online Search (`Ctrl+Shift+S`):** Exact 64-bit file-hash + smart title & parent-folder fallback across **35+ languages** (no API key or account) with automatic retry/backoff and clear API-vs-no-match feedback. Includes **in-player custom title retry** and **on-the-fly language switching** (ISO codes or names like `spanish`, `hindi`, `japanese`). Optional auto-finder is **OFF by default** and searches immediately when toggled ON for a sub-less file.
- **Persistent Memory & Reset:** Remembers manually loaded `.srt`/`.ass` files and sync offset (`z`/`x` to shift, `Shift+Z` to reset to `0.0s`) with atomic JSON saves so preferences and history stay crash-safe.

### Playback & Web Streams
- **Laptop & Desktop Ready:** `vo=gpu-next` + `d3d11` *(Windows)* / `vulkan` *(Linux)* + `hwdec=auto-safe`, smooth 24fps motion (`display-resample` + `oversample`), HDR→SDR tone-mapping, `[4K-Safe]` auto-profile, and optional **Anime4K v4 Fast** (`Ctrl+1` / `Ctrl+2` / `Ctrl+0`).
- **Ad-Free YouTube (`Ctrl+V` & `Alt+Q`):** SponsorBlock seekbar segments + auto-skip, plus click the bottom-left **Video icon** (or press `Alt+Q`) to switch resolution (4K / 1440p / 1080p60 / 720p / Audio Only) right inside mpv.
- **Clean Resume & Navigation:** Saves timestamp, track picks, and delays cleanly on quit (no stale filters/shaders); includes folder browser (`Shift+P`), undo/redo seek (`Ctrl+Z`/`Ctrl+Y`), anime intro skip (`k`), audio presets (`n`), scene bookmarks (`b`), and auto-pause on minimize.

### Tools & Maintenance
- **Zero-Flicker Single Instance (Windows):** Native C# launcher ([launcher/mpv-launcher.cs](launcher/mpv-launcher.cs)) compiled locally via Windows' built-in `csc.exe`.
- **Captures & Clips:** Series/season screenshot organizer (`s` / `Shift+S`, plus OSC screenshot button left-click with subs / right-click video-only) and FFmpeg MP4/GIF clip exporter from A–B loop (`l`).
- **Optional Discord Rich Presence (Windows):** Pure LuaJIT Windows IPC (**OFF by default**, zero background binaries or overhead).
- **Safe Release Updater:** Checks `mpv-notty` releases *(and `shinchiro` mpv builds on Windows)* without interrupting playback; re-running `install.sh` *(Linux)* or `update-mpv.ps1` *(Windows)* backs up first and preserves your watch history, bookmarks, and preferences *(plus `mpv.conf` & `modernx.conf` on Windows)*.

---

## Install

### Windows 10/11

```powershell
git clone https://github.com/Venkateswara-Sahu/mpv-notty.git
cd mpv-notty
powershell -ExecutionPolicy Bypass -File .\installer\install.ps1
```

Pick one of **3 modes** (no Administrator privileges required):
1. **Portable** (`-Mode Portable`) — completely isolated in `portable_config\`; zero Registry, `PATH`, or Start Menu changes.
2. **Standard** *(Default)* — installs to `LocalAppData` + Start Menu, leaves your default player and `mpv.net` untouched, and **auto-backs up any existing `%APPDATA%\mpv`** so uninstalling restores it cleanly.
3. **Default Video Player** (`-Mode DefaultPlayer`) — opt-in `HKCU` video format registration + opens Windows Default Apps.

**Uninstall** *(offers one-step restore of your pre-existing `%APPDATA%\mpv` backup)*:
```powershell
powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Programs\mpv\installer\uninstall.ps1"
```

### Linux (Wayland & X11)

```bash
git clone https://github.com/Venkateswara-Sahu/mpv-notty.git
cd mpv-notty
./installer/install.sh
```

Installs cleanly to `${XDG_CONFIG_HOME:-~/.config}/mpv` without root privileges, **auto-backs up any existing config** before modifying, and supports non-interactive flags:

```bash
./installer/install.sh --yes --mode full --gpu laptop --theme coral
```

- **Modes:** `--mode full` *(default, includes Anime4K v4 Fast)* or `--mode minimal` *(skips shaders)*
- **GPU:** `--gpu laptop` *(default, 4K-safe)* or `--gpu dedicated` *(enables `profile=high-quality`)*
- **Themes:** `--theme coral|amber|cyan|silver`

**Uninstall** *(offers one-step restore of your pre-existing `~/.config/mpv` backup)*:
```bash
~/.config/mpv/installer/uninstall.sh
```

See **[docs/SETUP.md](docs/SETUP.md)** for Linux & Windows optional tools (`Python 3`, `FFmpeg`, `yt-dlp`, `wl-clipboard`/`xclip`, `kdialog`/`zenity`), language config, HDR monitors, and troubleshooting.

---

## Shortcuts

Press **`F1`** inside mpv anytime for the searchable cheat sheet.

| Key | Action |
|---|---|
| `Right-Click` | Native Windows 11 menu *(Windows)* / Arrow-key ModernX `☰` menu *(Linux)* |
| `F1` | Searchable keyboard shortcuts cheat sheet |
| `Ctrl+O` / `Ctrl+V` | Open file / Open YouTube or web URL from clipboard |
| `Alt+Q` | Switch YouTube / web stream quality *(or click bottom-left Video icon)* |
| `Shift+P` / `h` | Folder-wise media browser / Recently watched history |
| `Ctrl+Shift+S` / `Ctrl+Shift+O` | Search subtitles online / Load local subtitle file |
| `z` / `x` / `Shift+Z` | Subtitle sync earlier (`-0.1s`) / later (`+0.1s`) / reset (`0.0s`) |
| `Ctrl+Z` / `Ctrl+Y` | Undo / Redo accidental seek |
| `k` | Skip anime intro (`+85s`) |
| `n` | Cycle audio presets (Default / Night Mode / Clear Voice / Bass Boost) |
| `Ctrl+1` / `Ctrl+2` / `Ctrl+0` | Anime4K Crisp / Soft / Off |
| `d` | Toggle debanding |
| `b` / `Shift+B` | Save scene bookmark / Jump to bookmark |
| `s` / `Shift+S` | Organized screenshot (with / without subtitles) |
| `l` | Set A–B loop (then `Capture → Export MP4 / GIF`) |

---

## Repo Layout

```text
mpv-notty/
├── config/
│   ├── linux/          # Linux-adapted mpv.conf & input.conf (Wayland / X11 + ModernX right-click)
│   ├── script-opts/    # modernx.conf, thumbfast.conf, autoload.conf, select.conf
│   ├── scripts/        # qol.lua (cross-platform Windows + Linux QoL suite)
│   ├── tools/          # sub_helper.py (cross-platform keyless online subtitle helper)
│   └── ...             # Windows mpv.conf, input.conf, VERSION
├── installer/
│   ├── install.sh      # Linux installer (Wayland & X11, --mode / --gpu / --theme / --yes)
│   ├── uninstall.sh    # Linux uninstaller (with one-step config backup restore)
│   ├── install.ps1     # Windows 3-mode installer (Portable / Standard / DefaultPlayer)
│   ├── update-mpv.ps1  # Windows safe updater (shinchiro mpv + mpv-notty releases)
│   └── uninstall.ps1   # Windows uninstaller (with one-step %APPDATA%\mpv restore)
├── launcher/           # mpv-launcher.cs (zero-flicker single-instance Windows C# launcher)
├── themes/             # Extra Nocturne accent palettes (Amber, Cyan, Silver)
└── docs/               # Detailed setup, languages, GPU/HDR tuning & troubleshooting
```

---

## Credits & License

Original configs, scripts, launcher, and installers are licensed under the [MIT License](LICENSE).
Upstream open-source projects fetched during install remain under their own licenses — see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
