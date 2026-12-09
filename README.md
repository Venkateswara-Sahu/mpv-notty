# mpv-notty

[![Release](https://img.shields.io/github/v/release/Venkateswara-Sahu/mpv-notty?style=flat-square&color=E85D4A)](https://github.com/Venkateswara-Sahu/mpv-notty/releases/latest)
[![Platform](https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-1f6feb?style=flat-square&logo=windows)](docs/SETUP.md)
[![Zero Binaries](https://img.shields.io/badge/Zero%20Binaries-Source%20Only-2ea043?style=flat-square)](#quick-install-windows-10--11-x64)
[![License: MIT](https://img.shields.io/github/license/Venkateswara-Sahu/mpv-notty?style=flat-square)](LICENSE)

A sleek, opinionated, zero-bloat **mpv** setup for Windows 10/11—built for anime, movies, and ad-free web streaming on both laptops and desktops.

> **Zero binary blobs in git.** The installer pulls official upstream releases directly from GitHub (`shinchiro/mpv-winbuild-cmake`, `ModernX`, `mpv-menu-plugin`, `thumbfast`, `Anime4K`) and compiles the tiny single-instance launcher locally from source.

<p align="center">
  <img src="assets/player.png" alt="mpv-notty playback UI with Nocturne Coral theme" width="880" />
</p>

<p align="center">
  <img src="assets/menu.png" alt="mpv-notty in-player keyboard-navigable menu" width="435" />
  <img src="assets/shaders.png" alt="mpv-notty Anime4K shader dropdown" width="435" />
</p>

---

## What Makes It Nice to Use

- **Nocturne Coral Aesthetic:** Matte obsidian menus, Cinema Coral (`#E85D4A`) seekbar & matching vertical volume bar, animated track dropdowns with **72 language flags**, rounded hover thumbnails, and unified animated toast cards. *(Extra accent palettes in [themes/README.md](themes/README.md).)*
- **Dual Menus That Actually Stay Out of Your Way:**
  - Native **Windows 11 dark-mode right-click menu** with live `✓` checkmarks and instant C++ file/folder/subtitle dialogs (with mpv 0.42's duplicate fallback menu disabled).
  - Top-left animated **`☰` menu** with full `↑`/`↓`/`←`/`→`/`Enter`/`Esc` keyboard navigation—never overrides volume while open.
- **Smart Local & Keyless Online Subtitles + Persistent Memory:**
  - Automatically loads local subtitles from torrent-style `Subs/` / `Subtitles/` / `Subs/<episode>/` folders (ranked by your `slang` preference, non-SDH first) without ever cross-matching different movies in shared folders like `Videos\` or `Downloads\`.
  - Press **`Ctrl+Shift+S`** anytime to search & pick from the top 15 ranked subtitle matches right inside mpv (exact 64-bit file-hash + title/episode match, zero login or API key, following your `slang` priority across **35+ languages**).
  - Optionally enable **`Subtitles → Auto-Find Missing Subtitles`** (OFF by default — zero unprompted network requests on local files) to auto-download a match only when no local subtitle exists.
  - Any external `.srt`/`.ass` you load manually (plus `z`/`x` sync offset, `Shift+Z` to reset) is remembered and auto-reloaded next time you reopen that video.
- **Smooth & Laptop-Friendly Rendering:** `vo=gpu-next` + `d3d11` + `hwdec=auto-safe`, judder-free 24fps motion (`display-resample` + `oversample`), HDR→SDR tone-mapping, `[4K-Safe]` auto-profile, and optional **Anime4K v4 Fast** shaders (`Ctrl+1` / `Ctrl+2` / `Ctrl+0`).
- **Everyday QoL Built Right In:**
  - **Clean On-Screen Titles:** Turns `The Dark Knight 2008 1080p BluRay...mkv` into `The Dark Knight (2008)`.
  - **Folder-Wise Media Browser (`Shift+P`)** + clean `autoload` (ignores subfolders and images).
  - **Ad-Free YouTube + SponsorBlock (`Ctrl+V` & `Alt+Q`):** Highlights & auto-skips sponsor segments on your seekbar, plus click the bottom-left **Video icon** (or press **`Alt+Q`**) on any YouTube/web stream to switch resolution (4K/1440p/1080p60/720p/Audio Only) right inside mpv.
  - **Optional Discord Rich Presence:** Pure LuaJIT Windows IPC (zero extra binaries, **OFF by default**) — toggle anytime under `System → Discord Rich Presence`.
  - **Clean Resume Playback:** Automatically remembers your exact timestamp, track selection, and subtitle sync on quit without restoring stale shaders or audio filters.
  - **Zero-Flicker Single-Instance Window** (`launcher/mpv-launcher.cs`).
  - **Audio Presets (`n`):** Default / Night Mode (Dialogue Boost) / Clear Voice / Bass Boost.
  - **Smart Anime OP/ED Skip** (`k` for `+85s` + opt-in Auto-Skip OP/ED chapters).
  - **Undo/Redo Seek** (`Ctrl+Z` / `Ctrl+Y`), **Auto-Pause on Minimize**, **Scene Bookmarks** (`b` / `Shift+B`), **Series/Season Screenshot Organizer** (`s`), **MP4 & GIF Clip Exporter**, **Shortcuts Cheat Sheet** (`F1`), and **Safe Release Updater** (checks both `mpv` and `mpv-notty`, asks `[y/N]` before touching configs so mpv-only updaters stay completely untouched).

---

## Quick Install (Windows 10 / 11 x64)

```powershell
git clone https://github.com/Venkateswara-Sahu/mpv-notty.git
cd mpv-notty
powershell -ExecutionPolicy Bypass -File .\installer\install.ps1
```

Choose from **3 modes** during install:
1. **Portable** — zero registry, `PATH`, or Start Menu changes (delete the folder to remove).
2. **Standard** *(Default)* — installs to `LocalAppData` + Start Menu, **leaving your current default player and `mpv.net` untouched**, and automatically backs up any existing `%APPDATA%\mpv` config so uninstalling restores it cleanly.
3. **Default Video Player** — opt-in `HKCU` video format registration (no admin required) + opens Windows Default Apps.

To uninstall later (and optionally restore your pre-existing `%APPDATA%\mpv` config):
```powershell
powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Programs\mpv\installer\uninstall.ps1"
```

For detailed setup, optional tools (`Python 3`, `FFmpeg`, `yt-dlp`), language config, HDR displays, and troubleshooting, see **[docs/SETUP.md](docs/SETUP.md)**.

---

## Essential Shortcuts *(Press `F1` inside mpv anytime)*

| Key | Action |
|---|---|
| `Right-Click` | Native Windows 11 menu (live `✓` checkmarks) |
| `F1` | Searchable Keyboard Shortcuts cheat sheet |
| `Ctrl+O` / `Ctrl+V` | Open file / Open YouTube or web URL from clipboard |
| `Alt+Q` | Switch YouTube / web stream quality (4K / 1080p60 / 720p / Audio) |
| `Shift+P` | Folder-wise media browser |
| `h` | Recently watched history |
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

## Credits & License

Original configs, scripts, launcher, and installer are licensed under the [MIT License](LICENSE).
Upstream open-source projects fetched during install remain under their own licenses—see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
