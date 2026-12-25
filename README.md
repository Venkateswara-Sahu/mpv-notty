# mpv-notty

[![Release](https://img.shields.io/github/v/release/Venkateswara-Sahu/mpv-notty?style=flat-square&color=ECEEF2&labelColor=101014)](https://github.com/Venkateswara-Sahu/mpv-notty/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/Venkateswara-Sahu/mpv-notty/ci.yml?style=flat-square&label=CI)](https://github.com/Venkateswara-Sahu/mpv-notty/actions/workflows/ci.yml)
[![Platform](https://img.shields.io/badge/Platform-Windows%2010%2F11%20%7C%20Linux-1f6feb?style=flat-square)](docs/SETUP.md)
[![Zero Binaries](https://img.shields.io/badge/Zero%20Binaries-Source%20Only-2ea043?style=flat-square)](#install)
[![License: MIT](https://img.shields.io/github/license/Venkateswara-Sahu/mpv-notty?style=flat-square)](LICENSE)

A lightweight, zero-bloat **mpv** setup for **Windows 10/11 & Linux (Wayland / X11)** — built for anime, movies, and ad-free YouTube on both laptops and desktops.

[Features](#features) · [Install](#install) · [Shortcuts](#shortcuts) · [Repo Layout](#repo-layout) · [Full Setup Guide](docs/SETUP.md)

> **v2.0.0 — Modular ModernX Fork & Studio Obsidian & Platinum UI:** First-class modular ModernX fork (`scripts/modernx/{main,menu_ext,picker}.lua`, replacing brittle runtime patching and removing legacy standalone `scripts/modernx.lua` on upgrade), **Studio Obsidian & Platinum** cinema identity, **Command Palette (`Ctrl+K` / right-click `☰`)**, **stay-open menus & inline steppers** (`−` / `+` / wheel / `Shift+click` / hover `Reset`), **unified glass CC & Audio popovers** with 3-letter MKV vector flags & smart 0-sub footer, **1-click flattened Anime4K shader popover**, **Online Subtitles modal** with editable title pill, language chips & live click-to-preview, **Recently Watched progress bars**, **Bookmarks with inline delete**, **frosted glass Volume & Temporary Seek HUDs**, **A–B loop seekbar range highlight**, **raised subtitles**, and a **Studio Obsidian idle canvas**.

<p align="center">
  <img src="assets/player.png" alt="mpv-notty Studio Obsidian & Platinum playback UI with A-B loop and Volume HUD" width="880" />
</p>

<p align="center">
  <img src="assets/menu.png" alt="mpv-notty stay-open menu with switches, keycaps, and inline steppers" width="435" />
  <img src="assets/palette.png" alt="mpv-notty Ctrl+K Command Palette with live search and switches" width="435" />
</p>

<p align="center">
  <img src="assets/subtitles.png" alt="mpv-notty Online Subtitles modal with language chips and live preview" width="435" />
  <img src="assets/shaders.png" alt="mpv-notty 1-click flattened Anime4K shader popover" width="435" />
</p>

---

## Features

### UI, Popovers & Command Palette
- **Studio Obsidian & Platinum Identity:** Deep obsidian glass surfaces (`#101014`) with crisp hairline borders (`#2A2C36`), neutral luminous platinum accents (`#ECEEF2`) that never clash with film color grading, strengthened edge scrims for bright scenes, raised subtitles (`raise_subtitles=yes`), and semantic colors reserved strictly for meaning (**Emerald** `#34D399` for ON switches & success, **Warm Amber** `#F59E0B` for A–B loop & muted state, **Soft Crimson** `#F87171` for errors). Full dynamic color inheritance works out of the box for custom themes & **Matugen/Pywal**. *(Extra palettes in [themes/README.md](themes/README.md).)*
- **Studio Obsidian Idle Canvas:** Centered obsidian aperture emblem with soft silver ambient halo, luminous platinum play triangle, wordmark, and quiet recessed keycap shortcuts (`Ctrl+O` Open · `Ctrl+V` URL · `h` Recent · `Ctrl+K` Palette).
- **Command Palette (`Ctrl+K` or right-click `☰`):** Unified frosted-glass modal with fuzzy search, live switches, recessed keycaps, active dots, wheel & keyboard navigation (`↑`/`↓`/`PgUp`/`PgDn`/`Home`/`End`), and full playback-key isolation while typing.
- **Stay-Open Menus & Inline Steppers:** Arrow-key navigable **`☰` menu** with tactile capsule switches, radio options, recessed keycaps, and **inline steppers** (`Subtitle Size`, `Subtitle Sync`, `Brightness`, `Contrast`, `Saturation`, `Gamma`) supporting `−`/`+`, mouse wheel, `Shift+click` big step, and hover **`Reset`** click-to-zero — paired with native **Windows 11 dark-mode right-click menu** + C++ dialogs (`mpv-menu-plugin`) on Windows and right-click ModernX menu + **`kdialog`/`zenity`** & **Wayland/X11 clipboard** on Linux.
- **Unified Glass Popovers & HUDs:**
  - **CC & Audio Track Popovers:** Consistent glass row highlights, active platinum dots, **72 vector language flags** with automatic 3-letter ISO-639-2 MKV normalization (`eng`, `jpn`, `spa`, etc.), plus a smart CC footer (`Search Subtitles Online...`, `Auto-Find Missing Subs` stay-open switch, `Load Subtitle File...`) even when a video has 0 tracks.
  - **1-Click Flattened Shader Popover:** Clicking the bottom-bar Shader button opens directly into `ANIME4K` (`Off`, `Mode A — Crisp`, `Mode B — Soft`) with live radio sync, and right-clicking cycles modes directly.
  - **Frosted Glass Volume & Temporary Seek HUDs + A–B Loop Seekbar:** Matching obsidian glass HUD pills positioned clear of subtitles, top-center animated toast cards that stay clear of menus and render above open modals, and amber A–B loop range + endcaps directly on the seekbar.
- **Clean On-Screen Titles:** Automatically strips scene, torrent, and streaming-site tags (correctly preserving titles like `Blade Runner 2049 (2017)`, `1917 (2019)`, and `2001 A Space Odyssey (1968)`) both on-screen and in watch history.

### Subtitles
- **Smart Offline `Subs/` Detection:** Auto-loads subtitles from movie torrent `Subs/` folders, TV pack `Subs/<episode>/` subfolders, and single-movie folders (ranked by your `slang`, non-SDH first) without ever cross-matching different movies in shared `Videos` or `Downloads` folders.
- **Online Subtitles Modal (`Ctrl+Shift+S`):** Keyless 64-bit file-hash + smart title & parent-folder search across **35+ languages** (**OpenSubtitles REST + keyless Cinemeta/OSv3 fallback + optional `SUBDL_API_KEY`**) rendered in a native glass picker with an **editable title pill**, **one-click language chips** (`Auto`, `EN`, `ES`, `HI`, `JA`, `FR`, `DE`, `PT`, `KO`, `AR`, `Other…`), **click-to-preview live loading** (`✓ Loaded`), and proper ISO-639-1 saved filenames (`.en`, `.es`, `.ja`, `.de`, `.fr`, etc.). Optional auto-finder is **OFF by default** and searches immediately when toggled ON for a sub-less file.
- **Persistent Memory, Sync & Auto-Sync:** Remembers manually loaded `.srt`/`.ass` files and sync offset (`z`/`x` ±0.1s, `Alt+z`/`Alt+x` ±1.0s, `Shift+Z` reset to `0.0s`, plus optional one-click **Auto-Sync** via `ffsubsync`/`alass`) with atomic JSON saves so preferences and history stay crash-safe.

### Playback & Web Streams
- **Laptop & Desktop Ready:** `vo=gpu-next` + `d3d11` *(Windows)* / `vulkan` *(Linux)* + `hwdec=auto-safe`, smooth 24fps motion (`display-resample` + `oversample`), HDR→SDR tone-mapping, `[4K-Safe]` auto-profile, and optional **Anime4K v4 Fast** (`Ctrl+1` / `Ctrl+2` / `Ctrl+0`).
- **Ad-Free YouTube (`Ctrl+V` & `Alt+Q`):** SponsorBlock seekbar segments + auto-skip, plus click the bottom-left **Video icon** (or press `Alt+Q`) to switch resolution (4K / 1440p / 1080p60 / 720p / Audio Only) inside a native glass picker.
- **Clean Resume, History & Bookmarks:** Saves timestamp, track picks, and delays cleanly on quit; includes **Recently Watched (`h`)** with mini progress bars, **Scene Bookmarks (`b` / `Shift+B`)** with inline `×` delete, **Folder Browser (`Shift+P`)**, undo/redo seek (`Ctrl+Z`/`Ctrl+Y`), anime intro skip (`k`), audio presets (`n`), and auto-pause on minimize.

### Tools & Maintenance
- **Zero-Flicker Single Instance (Windows & Linux):** Native C# launcher ([launcher/mpv-launcher.cs](launcher/mpv-launcher.cs)) on Windows + private per-user Unix socket launcher ([launcher/mpv-notty](launcher/mpv-notty)) and `.desktop` entry on Linux (pass `--new-window` anytime for a second window).
- **Captures & Subtitled Clips:** Series/season screenshot organizer (`s` / `Shift+S`, plus OSC screenshot button left-click with subs / right-click video-only) and FFmpeg MP4/GIF clip exporter from A–B loop (`l`) with optional **Burn Subtitles in Clips** toggle.
- **Optional Discord Rich Presence (Windows & Linux):** Pure LuaJIT FFI (**OFF by default**, zero background binaries or overhead — named pipes on Windows, native/Flatpak/Snap Unix sockets on Linux).
- **Safe Cross-Platform Updaters:** Both `install.sh --update` *(Linux)* and `update-mpv.ps1` *(Windows)* preserve your personal `mpv.conf`, `modernx.conf`, themes, watch history, bookmarks, and preferences while refreshing the modular `scripts/modernx/` suite and automatically cleaning up legacy standalone `scripts/modernx.lua`.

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

**One-line install** *(no clone required)*:
```bash
curl -fsSL https://raw.githubusercontent.com/Venkateswara-Sahu/mpv-notty/main/installer/install.sh | bash
```

**Or clone and customize:**
```bash
git clone https://github.com/Venkateswara-Sahu/mpv-notty.git
cd mpv-notty
./installer/install.sh --yes --mode full --gpu laptop --theme platinum
```

**Safe update later** *(preserves your `mpv.conf`, `modernx.conf`, Matugen/custom themes, watch history & prefs)*:
```bash
curl -fsSL https://raw.githubusercontent.com/Venkateswara-Sahu/mpv-notty/main/installer/install.sh | bash -s -- --update
```

- Installs cleanly to `${XDG_CONFIG_HOME:-~/.config}/mpv` + `~/.local/bin/mpv-notty` without root privileges, and **auto-backs up any existing config** before modifying.
- **Modes:** `--mode full` *(default, includes Anime4K v4 Fast)* or `--mode minimal` *(skips shaders)*
- **GPU:** `--gpu laptop` *(default, 4K-safe)* or `--gpu dedicated` *(enables `profile=high-quality`)*
- **Themes:** `--theme platinum|amber|cyan|crimson` *(plus Matugen/Pywal dynamic theming in [themes/README.md](themes/README.md))*

**Uninstall** *(offers one-step restore of your pre-existing `~/.config/mpv` backup)*:
```bash
~/.config/mpv/installer/uninstall.sh
```

See **[docs/SETUP.md](docs/SETUP.md)** for Linux & Windows optional tools (`Python 3`, `FFmpeg`, `yt-dlp`, `wl-clipboard`/`xclip`, `kdialog`/`zenity`), language config, HDR monitors, and troubleshooting.

---

## Shortcuts

Press **`F1`** inside mpv anytime for the searchable keyboard shortcuts modal.

| Key | Action |
|---|---|
| `Ctrl+K` / `Right-Click ☰` | Command Palette (fuzzy-search actions, switches & tools) |
| `Right-Click` | Native Windows 11 menu *(Windows)* / Stay-open ModernX `☰` menu *(Linux)* |
| `F1` | Searchable keyboard shortcuts modal |
| `Ctrl+O` / `Ctrl+V` | Open file / Open YouTube or web URL from clipboard |
| `Alt+Q` | Switch YouTube / web stream quality *(or click bottom-left Video icon)* |
| `Shift+P` / `h` | Folder-wise media browser / Recently watched history (with progress bars) |
| `Ctrl+Shift+S` / `Ctrl+Shift+O` | Online subtitles modal / Load local subtitle file |
| `z` / `x` / `Shift+Z` | Subtitle sync ±0.1s (`Alt+z` / `Alt+x` for ±1.0s) / reset (`0.0s`) |
| `Ctrl+Z` / `Ctrl+Y` | Undo / Redo accidental seek |
| `k` | Skip anime intro (`+85s`) |
| `n` | Cycle audio presets (Default / Night Mode / Clear Voice / Bass Boost) |
| `Ctrl+1` / `Ctrl+2` / `Ctrl+0` | Anime4K Crisp / Soft / Off |
| `d` | Toggle debanding |
| `b` / `Shift+B` | Save scene bookmark / Jump to or delete bookmarks |
| `s` / `Shift+S` | Organized screenshot (with / without subtitles) |
| `l` | Set A–B loop with seekbar range highlight (then `Capture → Export MP4 / GIF`) |

---

## Repo Layout

```text
mpv-notty/
├── config/
│   ├── linux/              # Linux-adapted mpv.conf & input.conf (Wayland / X11 + ModernX right-click)
│   ├── script-opts/        # modernx.conf (Studio Obsidian & Platinum), thumbfast.conf, autoload.conf, select.conf
│   ├── scripts/
│   │   ├── modernx/        # Modular ModernX fork: main.lua, menu_ext.lua (glass UI/HUDs/steppers), picker.lua (modals)
│   │   └── qol.lua         # Cross-platform Windows + Linux QoL suite
│   ├── tools/              # sub_helper.py (cross-platform keyless online subtitle helper)
│   └── ...                 # Windows mpv.conf, input.conf, VERSION
├── installer/
│   ├── install.sh          # Linux installer & --update mode (supports one-line curl | bash)
│   ├── uninstall.sh        # Linux uninstaller (with one-step config backup restore)
│   ├── install.ps1         # Windows 3-mode installer (Portable / Standard / DefaultPlayer)
│   ├── update-mpv.ps1      # Windows safe updater (shinchiro mpv + modular ModernX + QoL scripts)
│   └── uninstall.ps1       # Windows uninstaller (with one-step %APPDATA%\mpv restore)
├── launcher/
│   ├── mpv-launcher.cs     # Zero-flicker single-instance Windows C# launcher
│   └── mpv-notty           # Single-instance Linux Unix-socket launcher + .desktop integration
├── themes/                 # Accent palettes (Platinum, Amber, Cyan, Crimson) & Matugen/Pywal guide
└── docs/                   # Detailed setup, languages, GPU/HDR tuning & troubleshooting
```

---

## Credits & License

Original configs, scripts, launcher, and installers are licensed under the [MIT License](LICENSE).
Upstream open-source projects fetched during install remain under their own licenses — see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
