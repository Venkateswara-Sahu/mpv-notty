# Setup & Customization Guide

This guide covers installation modes, optional tools, language configuration, hardware tuning, themes, and troubleshooting for **mpv-notty**.

---

## 1. Installing mpv-notty

Open **PowerShell** (no Administrator privileges required) and run:

```powershell
git clone https://github.com/Venkateswara-Sahu/mpv-notty.git
cd mpv-notty
powershell -ExecutionPolicy Bypass -File .\installer\install.ps1
```

### Install Modes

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

---

## 2. Optional Companion Tools

Everything core works out of the box. Install any of these optional tools if you want their extra features:

```powershell
# Online keyless subtitle auto-finder & Ctrl+Shift+S search
winget install Python.Python.3.12

# MP4 & GIF clip exporter (Capture -> Export MP4 / GIF)
winget install Gyan.FFmpeg

# Ad-free YouTube & web video playback via Ctrl+V
winget install yt-dlp.yt-dlp
```

After installing any of these, restart mpv (or open a fresh terminal/login if `PATH` hasn't refreshed yet).

---

## 3. Changing Audio & Subtitle Languages

Open `%APPDATA%\mpv\mpv.conf` (or `portable_config\mpv.conf`) and edit:

```ini
alang=jpn,jp,eng,en
slang=eng,en
```

Examples:
- **Spanish subtitles (Latin America → Spain → English fallback):** `slang=es-419,es,en`
- **Hindi subtitles (with English fallback):** `slang=hi,en`
- **French subtitles:** `slang=fr,en`

Embedded MKV track selection, local torrent `Subs/` / `Subtitles/` folder auto-loading, **and** the online subtitle finder (`sub_helper.py`) all follow `slang` in priority order across 35+ languages.

---

## 4. Hardware & Display Tuning

### Laptop / Integrated GPU *(Default)*
Pre-tuned for Intel Iris Xe / UHD and AMD Radeon integrated graphics:
- `vo=gpu-next` + `gpu-api=d3d11` + `hwdec=auto-safe`
- `[4K-Safe]` auto-profile automatically disables Anime4K & debanding on 1440p/4K videos so fans stay quiet and frame drops stay at `0`.

### Dedicated GPU (GTX / RTX / RX)
Select **Option 2** during install, or uncomment `profile=high-quality` near the top of `mpv.conf`.

### True HDR / OLED Monitors
If Windows HDR is enabled on an HDR display, uncomment this line in `mpv.conf`:
```ini
target-colorspace-hint=yes
```

---

## 5. Switching Accent Themes

**Nocturne Coral** is active by default. To switch to **Studio Amber**, **Slate Cyan**, or **Monochrome Silver**, copy the 8 color lines from [themes/README.md](../themes/README.md) into `script-opts/modernx.conf`.

---

## 6. Updating & Uninstalling

- **Check for updates:** Inside mpv, click **System → Check for Updates** — checks both `shinchiro` mpv builds and `mpv-notty` GitHub releases in parallel without interrupting playback.
- **Update safely:** Click **System → Update mpv & Config Now** — saves your current playback spot, updates the `mpv` binary, and asks `[y/N]` before touching `mpv-notty` scripts (so mpv-only updaters stay untouched). When updating configs, it creates a timestamped backup first and **preserves** your personal `mpv.conf`, `modernx.conf`, `qol_prefs.json`, and bookmarks.
- **Optional Discord Rich Presence:** Toggle **System → Discord Rich Presence** (OFF by default, zero background overhead when disabled). Make sure *"Display current activity as a status message"* is enabled in Discord's **Settings → Activity Privacy**.
- **Uninstall cleanly** *(works even if you deleted the cloned repo)*:
  ```powershell
  powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Programs\mpv\installer\uninstall.ps1"
  ```
  Removes binaries, Start Menu shortcut, `PATH` entry, and `HKCU` file associations—and automatically offers to restore your previous `%APPDATA%\mpv` config if one was backed up during install (otherwise asks before deleting `%APPDATA%\mpv`).

---

## 7. Troubleshooting

- **Online subtitle search says "Python 3 not found":** Install Python 3 (`winget install Python.Python.3.12`) and make sure "Add Python to PATH" is enabled.
- **Clip/GIF export says "FFmpeg not found":** Install FFmpeg (`winget install Gyan.FFmpeg`) and restart mpv.
- **YouTube link (`Ctrl+V`) fails to play:** Update `yt-dlp` (`yt-dlp -U` or `winget upgrade yt-dlp.yt-dlp`).
- **Two right-click menus appear on mpv 0.41/0.42+:** Make sure `script-opts/select.conf` contains `populate_menu_data=no` (included by default in `mpv-notty`).
- **Check playback performance / hardware decoding:** Press `Shift+I` (`System → Stats Overlay`) and verify `hwdec: d3d11va` and `Dropped: 0`.
