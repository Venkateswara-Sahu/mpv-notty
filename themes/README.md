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

---

## 5. Dynamic Wallpaper Themes on Linux (Matugen / Pywal)

On Linux desktops (Hyprland, KDE Plasma, Sway, Niri, CachyOS, etc.), you can sync **mpv-notty** automatically with your wallpaper using **Matugen** (Material You) or **Pywal** — and `./installer/install.sh --update` preserves your custom `mpv.conf`, `modernx.conf`, and `colors-*.conf` automatically.

### Quick Matugen Setup

1. Add an include line to `~/.config/mpv/mpv.conf`:
   ```ini
   include=~~/colors-matugen.conf
   ```
2. Add two templates to `~/.config/matugen/config.toml`:
   ```toml
   [templates.mpv_bg]
   input_path = '~/.config/matugen/templates/mpv-colors.conf'
   output_path = '~/.config/mpv/colors-matugen.conf'

   [templates.mpv_modernx]
   input_path = '~/.config/matugen/templates/modernx.conf'
   output_path = '~/.config/mpv/script-opts/modernx.conf'
   ```
3. In `mpv-colors.conf`:
   ```ini
   background-color="{{colors.surface_dim.default.hex}}"
   ```
4. In `modernx.conf` (replace the palette lines with Material You tokens):
   ```ini
   osc_color={{colors.surface_dim.default.hex}}
   title_color={{colors.on_surface.default.hex}}
   time_color={{colors.on_surface_variant.default.hex}}
   seekbarfg_color={{colors.primary.default.hex}}
   seekbarbg_color={{colors.surface_container_highest.default.hex}}
   seekbar_cache_color={{colors.primary_container.default.hex}}
   chapter_marker_color={{colors.primary.default.hex}}
   chapter_marker_current_color={{colors.tertiary.default.hex}}
   hover_effect_color={{colors.primary.default.hex}}
   track_menu_bg_color={{colors.surface_container.default.hex}}
   track_menu_border_color={{colors.outline_variant.default.hex}}
   toast_info_color={{colors.primary.default.hex}}
   toast_bg_color={{colors.surface_container.default.hex}}
   toast_bg_border_color={{colors.outline_variant.default.hex}}
   toast_text_color={{colors.on_surface.default.hex}}
   ```

Now every wallpaper change updates both the mpv canvas, ModernX OSC, menus, and toast cards automatically!
