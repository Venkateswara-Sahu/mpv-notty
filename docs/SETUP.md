# Setup & Customization Guide

This guide covers installation modes, Windows & Linux requirements, optional tools, language configuration, hardware tuning, themes, and troubleshooting for **mpv-notty**.

---

## 1. Installing mpv-notty

### Windows 10/11

Open **PowerShell** (no Administrator privileges required) and run:

```powershell
git clone https://github.com/Venkateswara-Sahu/mpv-notty.git
cd mpv-notty
powershell -ExecutionPolicy Bypass -File .\installer\install.ps1
```

#### Windows Install Modes

1. **Portable (`-Mode Portable`)**
   - Extracts mpv and all configs into a single folder (`.\mpv-notty-portable` by default).
   - Makes **zero** changes to your Windows Registry, `PATH`, or Start Menu.
   - Delete the folder at any time to remove everything cleanly.
2. **Standard (`-Mode Standard`)** *(Default)*
   - Installs mpv to `%LOCALAPPDATA%\Programs\mpv`, configs to `%APPDATA%\mpv`, adds `mpv` to your User `PATH`, and creates a Start Menu shortcut.
   - **Does not change your default video player** (`mpv.net`, VLC, and Windows Media Player remain untouched).
   - If you already have a vanilla `%APPDATA%\mpv` config, it is automatically moved to `%APPDATA%\mpv-backup-before-notty-<timestamp>` (preventing leftover script conflicts) and can be restored in one step by `uninstall.ps1`.
3. **Standard + Default Video Player (`-Mode DefaultPlayer`)**
   - Same as Standard, plus registers 24 common video formats (`.mkv`, `.mp4`, `.webm`, `.avi`, `.mov`, etc.) under `HKCU` and opens **Windows Settings → Default apps → mpv** so you can confirm with one click.

> **Non-interactive & older CPU flags:** Pass `-GpuProfile Laptop` or `-GpuProfile Dedicated`, or `-CpuArch standard` for pre-2015 CPUs without AVX2:
> ```powershell
> powershell -ExecutionPolicy Bypass -File .\installer\install.ps1 -Mode Portable -GpuProfile Laptop -CpuArch standard
> ```

### Linux (Wayland & X11)

Make sure `mpv`, `curl`, `tar`, and `python3` are installed, then run either the one-line installer:

```bash
curl -fsSL https://raw.githubusercontent.com/Venkateswara-Sahu/mpv-notty/main/installer/install.sh | bash
```

or from a cloned repo:

```bash
git clone https://github.com/Venkateswara-Sahu/mpv-notty.git
cd mpv-notty
./installer/install.sh
```

- Installs cleanly into `${XDG_CONFIG_HOME:-~/.config}/mpv` plus a single-instance launcher at `~/.local/bin/mpv-notty` and desktop entry (`mpv-notty.desktop`) without root privileges.
- Automatically moves any existing non-notty config to `mpv-backup-before-notty-<timestamp>` so `uninstall.sh` can restore it in one step (re-installs/updates back up to `mpv-notty-backup-<timestamp>` so they never shadow your original pre-notty backup).
- Supports non-interactive flags:
  ```bash
  ./installer/install.sh --yes --mode full --gpu laptop --theme platinum
  ```
  - `-u, --update` — safe update mode (updates managed scripts, modular ModernX UI `scripts/modernx/{main,menu_ext,picker}.lua`, `input.conf` & launcher, and removes legacy `scripts/modernx.lua`, while preserving your `mpv.conf`, `modernx.conf`, themes, watch history & preferences)
  - `--mode full|minimal` (`full` includes Anime4K v4 Fast shaders; `minimal` skips them)
  - `--gpu laptop|dedicated` (`dedicated` enables `profile=high-quality`)
  - `--theme platinum|amber|cyan|crimson`
  - `--no-launcher` — skip installing `~/.local/bin/mpv-notty` and `.desktop` entry

#### Linux vs. Windows Differences
- **Right-click menu & Command Palette:** Linux uses ModernX's stay-open, arrow-key navigable **`☰` menu** on right-click (`script-message-to modernx toggle-adv-menu`) with capsule toggles, radio dots, inline steppers (`−`/`+`/wheel/`Shift+click`/hover `Reset`), and submenu status badges alongside the native **`Ctrl+K` Command Palette** (or right-click `☰`) and glass pickers instead of the Windows-only Win32 `mpv-menu-plugin`. *(Windows users get the full modular ModernX `☰` menu, inline steppers, and glass pickers too, alongside the native Win11 menu.)*
- **File dialogs & clipboard:** `Ctrl+O` / `Ctrl+Shift+O` / `Ctrl+Shift+A` use `kdialog` with automatic fallback to `zenity`; `Ctrl+V` uses `wl-paste` on Wayland with automatic fallback to `xclip` / `xsel` on X11.
- **Single-instance & IPC:** `~/.local/bin/mpv-notty` reuses an open window via a private per-user Unix socket (`$XDG_RUNTIME_DIR/mpv-notty-<uid>.sock`); pass `--new-window` for a second independent window.
- **Video backend:** Uses `vo=gpu-next`, `gpu-api=vulkan`, `hwdec=auto-safe`, and auto-detected system sans-serif fonts (`Inter`, `Noto Sans`, `DejaVu Sans`, or `Liberation Sans`).
- **Updates:** Update `mpv` via your distro package manager (`pacman` / `apt` / `dnf`) and run `./installer/install.sh --update` (or the `curl | bash -s -- --update` one-liner) to update `mpv-notty` safely without touching your `mpv.conf` or custom theme.

---

## 2. Optional Companion Tools

Everything core works out of the box. Install any of these optional tools if you want their extra features:

### Windows

```powershell
# Online keyless subtitle auto-finder & Ctrl+Shift+S search
winget install Python.Python.3.12

# MP4 & GIF clip exporter (Capture -> Export MP4 / GIF)
winget install Gyan.FFmpeg

# Ad-free YouTube & web video playback via Ctrl+V
winget install yt-dlp.yt-dlp
```

### Linux

```bash
# Arch / CachyOS
sudo pacman -S mpv python curl ffmpeg yt-dlp wl-clipboard kdialog xdg-utils
# (On X11, replace wl-clipboard with xclip or xsel; on GTK desktops, zenity works instead of kdialog)

# Debian / Ubuntu
sudo apt install mpv python3 curl ffmpeg yt-dlp wl-clipboard zenity xdg-utils

# Fedora
sudo dnf install mpv python3 curl ffmpeg yt-dlp wl-clipboard zenity xdg-utils
```

After installing any of these, restart mpv (or open a fresh terminal/login if `PATH` hasn't refreshed yet).

---

## 3. Changing Audio & Subtitle Languages

Open `%APPDATA%\mpv\mpv.conf` *(Windows)*, `portable_config\mpv.conf` *(Portable)*, or `~/.config/mpv/mpv.conf` *(Linux)* and edit:

```ini
alang=jpn,jp,eng,en
slang=eng,en
```

Examples:
- **Spanish subtitles (Latin America → Spain → English fallback):** `slang=es-419,es,en`
- **Hindi subtitles (with English fallback):** `slang=hi,en`
- **French subtitles:** `slang=fr,en`

Embedded MKV track selection, local torrent `Subs/` / `Subtitles/` folder auto-loading, **and** the online subtitle finder (`sub_helper.py`) all follow `slang` in priority order across 35+ languages. You can also override the online search language on the fly inside **`Ctrl+Shift+S`** via **Change search language...** (accepts ISO codes like `spa`/`hin`/`jpn` or full names like `spanish`/`hindi`/`japanese`), or retry with a custom title if a file has an unusual name.

> **Optional subtitle enhancements:**
> - **Auto-Sync (`Subtitles → Auto-Sync Subtitle`):** Install `ffsubsync` (`pipx install ffsubsync`) or `alass` to align out-of-sync external subtitles directly to the audio track.
> - **Optional SubDL fallback:** Export `SUBDL_API_KEY` in your shell environment to enable SubDL as a tertiary fallback behind OpenSubtitles REST and keyless Cinemeta/OSv3.

---

## 4. Hardware & Display Tuning

### Laptop / Integrated GPU *(Default)*
Pre-tuned for Intel Iris Xe / UHD and AMD Radeon integrated graphics:
- `vo=gpu-next` + `gpu-api=d3d11` *(Windows)* / `gpu-api=vulkan` *(Linux)* + `hwdec=auto-safe`
- `[4K-Safe]` auto-profile automatically disables Anime4K & debanding on 1440p/4K videos so fans stay quiet and frame drops stay at `0`.

### Dedicated GPU (GTX / RTX / RX)
Select **Option 2** during install (or pass `--gpu dedicated` / `-GpuProfile Dedicated`), or uncomment `profile=high-quality` near the top of `mpv.conf`.

### True HDR / OLED Monitors
If HDR is enabled on your Windows display or Wayland compositor, uncomment this line in `mpv.conf`:
```ini
target-colorspace-hint=yes
```

---

## 5. Switching Accent Themes

**Studio Obsidian & Platinum** is active by default (deep obsidian `#101014` glass with luminous `#ECEEF2` platinum accents, plus semantic emerald/amber/crimson reserved strictly for meaning).
- **Linux (at install time):** Pass `--theme platinum|amber|cyan|crimson` to `./installer/install.sh` (or pick interactively).
- **Switch anytime (Linux & Windows):** Copy the 8 color lines for **Studio Amber**, **Slate Cyan**, or **Cinema Crimson** (or configure dynamic **Matugen / Pywal** syncing) from [themes/README.md](../themes/README.md) into:
  - **Linux:** `~/.config/mpv/script-opts/modernx.conf`
  - **Windows:** `%APPDATA%\mpv\script-opts\modernx.conf` *(or `portable_config\script-opts\modernx.conf`)*

---

## 6. Updating & Uninstalling

### Checking & Updating
- **Check for updates:** Inside mpv, click **System → Check for Updates** — checks `mpv-notty` GitHub releases *(and `shinchiro` mpv builds in parallel on Windows)* without interrupting playback.
- **Update safely on Windows:** Click **System → Update mpv & Config Now** — saves your current playback spot, updates the `mpv` binary, and asks `[y/N]` before touching `mpv-notty` scripts (so mpv-only updaters stay untouched). When updating configs, it creates a timestamped backup first, refreshes the modular `scripts/modernx/` UI (removing legacy `scripts/modernx.lua`), and **preserves** your personal `mpv.conf`, `modernx.conf`, `qol_prefs.json`, and bookmarks.
- **Update safely on Linux:** Update `mpv` through your distro package manager (`pacman`, `apt`, `dnf`), then run `./installer/install.sh --update` (or `curl -fsSL https://raw.githubusercontent.com/Venkateswara-Sahu/mpv-notty/main/installer/install.sh | bash -s -- --update`). It creates a `mpv-notty-backup-*` snapshot first and **preserves** your `mpv.conf`, `modernx.conf`, Matugen/custom themes, watch history, bookmarks, and preferences.
- **Optional Discord Rich Presence *(Windows & Linux)*:** Toggle **System → Discord Rich Presence** (OFF by default, zero background overhead when disabled; supports native, Flatpak, and Snap Discord sockets on Linux). Make sure *"Display current activity as a status message"* is enabled in Discord's **Settings → Activity Privacy**.

### Uninstalling
- **Windows** *(works even if you deleted the cloned repo)*:
  ```powershell
  powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Programs\mpv\installer\uninstall.ps1"
  ```
  Removes binaries, Start Menu shortcut, `PATH` entry, and `HKCU` file associations — and automatically offers to restore your previous `%APPDATA%\mpv` config if one was backed up during install (otherwise asks before deleting `%APPDATA%\mpv`).
- **Linux** *(works even if you deleted the cloned repo)*:
  ```bash
  ~/.config/mpv/installer/uninstall.sh
  ```
  Automatically offers to restore your pre-notty config backup if one exists, otherwise asks before deleting `~/.config/mpv`. *(Supports `-y` / `--restore` / `--no-restore` flags.)*

---

## 7. Troubleshooting

- **Online subtitle search says "Python 3 not found":**
  - **Windows:** Install Python 3 (`winget install Python.Python.3.12`) and make sure *"Add Python to PATH"* is enabled.
  - **Linux:** Install Python 3 via your package manager (`sudo pacman -S python`, `sudo apt install python3`, or `sudo dnf install python3`).
- **Clip/GIF export says "FFmpeg not found":**
  - **Windows:** `winget install Gyan.FFmpeg` and restart mpv.
  - **Linux:** `sudo pacman -S ffmpeg`, `sudo apt install ffmpeg`, or `sudo dnf install ffmpeg`.
- **YouTube link (`Ctrl+V`) fails to play:** Update `yt-dlp` (`winget upgrade yt-dlp.yt-dlp` on Windows, or your distro package manager / `yt-dlp -U` on Linux).
- **Two right-click menus appear on mpv 0.41/0.42+ *(Windows)*:** Make sure `script-opts/select.conf` contains `populate_menu_data=no` (included by default in `mpv-notty`).
- **Check playback performance / hardware decoding:** Press `Shift+I` (`System → Stats Overlay`) and verify `hwdec: d3d11va` *(Windows)* or `hwdec: vaapi` / `nvdec` / `vulkan` *(Linux)* and `Dropped: 0`.
- **Linux `Ctrl+O`, `Ctrl+V`, or "Open Screenshots/Clips Folder" reports a missing tool:** Install `kdialog` or `zenity` for native file dialogs, `wl-clipboard` *(Wayland)* or `xclip`/`xsel` *(X11)* for clipboard URLs, and `xdg-utils` (`xdg-open`) for opening folders.
