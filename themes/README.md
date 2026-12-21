# Accent Themes for mpv-notty

**Nocturne Coral** is active by default in `config/script-opts/modernx.conf`.

- **Linux (at install time):** Pick a theme interactively in `./installer/install.sh`, or pass `--theme coral|amber|cyan|silver` directly (for example: `./installer/install.sh --yes --theme cyan`).
- **Switch anytime (Linux & Windows):** Replace the `# Palette` block in your installed `modernx.conf` with any of the palettes below:
  - **Linux:** `~/.config/mpv/script-opts/modernx.conf` *(or `${XDG_CONFIG_HOME}/mpv/script-opts/modernx.conf`)*
  - **Windows (Standard / DefaultPlayer):** `%APPDATA%\mpv\script-opts\modernx.conf`
  - **Windows (Portable):** `<portable-folder>\portable_config\script-opts\modernx.conf`

---

## 1. Nocturne Coral *(Default — `--theme coral`)*
Warm cinema vermilion on matte obsidian surfaces.
```ini
seekbarfg_color=#E85D4A
seekbar_cache_color=#9E4A40
chapter_marker_color=#E85D4A
chapter_marker_current_color=#F5C4B8
hover_effect_color=#F27D6B
window_controls_close_hover=#E85D4A
window_controls_minmax_hover=#F29E8E
toast_info_color=#E85D4A
```

## 2. Studio Amber *(`--theme amber`)*
Warm golden-amber accent for dark-room movie watching.
```ini
seekbarfg_color=#F0A538
seekbar_cache_color=#9E6D25
chapter_marker_color=#F0A538
chapter_marker_current_color=#FCE2B8
hover_effect_color=#F5BE62
window_controls_close_hover=#E85D4A
window_controls_minmax_hover=#F5BE62
toast_info_color=#F0A538
```

## 3. Slate Cyan *(`--theme cyan`)*
Cool minimalist teal-cyan on deep charcoal.
```ini
seekbarfg_color=#38BDF8
seekbar_cache_color=#1D6B8E
chapter_marker_color=#38BDF8
chapter_marker_current_color=#BAE6FD
hover_effect_color=#7DD3FC
window_controls_close_hover=#F87171
window_controls_minmax_hover=#7DD3FC
toast_info_color=#38BDF8
```

## 4. Monochrome Silver *(`--theme silver`)*
Ultra-clean distraction-free cinema greyscale.
```ini
seekbarfg_color=#E5E5EA
seekbar_cache_color=#6E6E78
chapter_marker_color=#D1D1D6
chapter_marker_current_color=#FFFFFF
hover_effect_color=#FFFFFF
window_controls_close_hover=#E85D4A
window_controls_minmax_hover=#D1D1D6
toast_info_color=#E5E5EA
```
