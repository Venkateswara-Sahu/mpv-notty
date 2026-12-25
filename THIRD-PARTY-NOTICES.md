# Third-Party Notices

`mpv-notty` does not redistribute compiled binaries in this repository.
During installation, `installer/install.ps1` (Windows) and `installer/install.sh` (Linux) download the following open-source projects directly from their official repositories. All rights remain with their respective authors:

- **mpv** — https://github.com/mpv-player/mpv (GPLv2+ / LGPLv2.1+)
  - Includes `autoload.lua` from `mpv/TOOLS/lua/autoload.lua`.
- **shinchiro mpv-winbuild-cmake** — https://github.com/shinchiro/mpv-winbuild-cmake (Windows builds of mpv)
- **ModernX (zydezu & AlwaysBorderRadius/mpv-desuka fork)** — https://github.com/zydezu/ModernX & https://github.com/AlwaysBorderRadius/mpv-desuka (GPLv3 / LGPLv2.1+)
  - `config/scripts/modernx/` is a modularized fork of ModernX (`main.lua`, `menu_ext.lua`, `picker.lua`) under GPLv3 / LGPLv2.1+. `flag-assets.lua` and `fluent-system-icons.ttf` are downloaded from upstream during install.
- **mpv-menu-plugin** by `tsl0922` — https://github.com/tsl0922/mpv-menu-plugin (GPLv2)
- **thumbfast** by `po5` — https://github.com/po5/thumbfast (MPL-2.0)
- **Anime4K** by `bloc97` — https://github.com/bloc97/Anime4K (MIT)
- **SponsorBlock API** — https://sponsor.ajay.app (used optionally for YouTube segment skipping)
- **OpenSubtitles REST API** — https://www.opensubtitles.org (used optionally for keyless subtitle lookup)
