# Iron Studio v2.0.0 — KDE Plasma 6.8 Desktop Suite

A lightweight, **zero-blur / zero-shader** Material 3 Expressive & Pylon OS 0.3 desktop suite for KDE Plasma 6.8+ (Wayland), tuned for crisp typography and low GPU/CPU overhead (including open-source `nouveau` / Mesa setups with `QSG_RENDER_LOOP=basic`).

## Highlights in v2.0.0
- **Unified `Iron Settings` hub (`bin/iron-settings`)**: Consolidates **Iron Settings**, **Iron Studio**, and **Dynamic Island Settings** into a single 3-group / 9-section GTK4/Libadwaita app with colorful circular sidebar badges, live `1.5s` profile switching, expandable Search indexing every setting + KCM deep-links, Cairo `HoldConfirmButton` destructive actions, and `--section` deep-links (all CLI backends preserved).
- **Iron Files (`bin/iron-files`)**: Fast, GTK4/Libadwaita/Cairo Material 3 Expressive file manager with circular sidebar badges, breadcrumb/editable path bar, `spotlight-doc-search` content search integration, async cached thumbnails, Grid/List glide toggle, safe Trash + Undo toast, and live Iron Studio theme syncing.
- **Pylon OS 0.3 / Pixel M3 Expressive palettes**: Full-system dynamic syncing across Plasma panels, `iron-obsidian` SVGs, `IronActive.colors`, zero-blur `Kvantum` (`IronActive.kvconfig` + rounded `itemview-pressed` arcs), `Tela-circle` circular icons, and `gtk-3.0`/`gtk-4.0` CSS (`pylon-lavender`, `pylon-teal`, `pylon-berry`, `pylon-garden`, `pylon-expressive`, plus classic dark profiles).
- **Borderless floating popups & new Pylon widgets**: Standalone `PlasmaCore.Dialog.NoBackground` popups for `controlcenter` (with inline Android 18 Tile Editor, live Wi-Fi SSID & Bluetooth device names on Wide tiles) and `pyloncalendar`, plus `pylonclock` (12-lobe scalloped M3 analog clock).
- **Dynamic Island bridges**: `di-ai-bridge` (auto-detects installed local AI tools like Antigravity while hiding uninstalled tools) and `di-power-action` (countdown toast trigger with safe Cancel).
- **Iron SDDM theme (`sddm-theme/iron-sddm/`)**: Mirrors `org.moughit.ironlock` with 1-click sync via `sync-ironlock-to-sddm.sh` (`bg.jpg` intentionally excluded from the repo and synced from your lock screen wallpaper).

## Components

### Desktop Apps & Helpers (`bin/`)
- **`iron-settings`** — Unified Android 18 / Pylon OS 0.3 hub (Network, Devices, Display & Sound, Wallpaper & Style, Desktop & Dock, Dynamic Island & AI, Lock Screen & Login, Notifications & Modes, Apps & System).
- **`iron-files`** — Material 3 Expressive GTK4 file manager (keeps native Dolphin untouched).
- **`iron-studio`** — Shared backend engine & CLI (`--list-profiles`, `--apply-profile`, `--apply-mode`, `--sync-wallpaper`, `--export-profile`, `--import-profile`, `--save-profile`, `--confirm-revert`, `--legacy-gui`). Interactive launches redirect to `iron-settings`.
- **`iron-weather-app`** — Multi-city Open-Meteo weather app with 24h spline curve, 7-day thermal bars, Sunrise/Sunset arc, live theme sync, and 15-minute local JSON cache.
- **`iron-mode`** — CLI mode switcher (`standard`, `zen`, `creator`, `status`).
- **`iron-palette`** — Keyboard-first command palette (`Super+Shift+I`).
- **`dynamic-island-settings`** — Importable helper & `--plasma` launcher (interactive launches redirect to `iron-settings --section dynamic-island`).
- **`spotlight-doc-search`** — Fast, Baloo-free document content search (`rga` / `rg` + native `.docx`/`.odt` scanning, 2s timeout).
- **`di-ai-bridge`** — Lightweight auto-detect bridge for local AI coding tools.
- **`di-power-action`** — Dynamic Island shutdown/reboot/logout countdown trigger (`cancel` supported).
- **`sync-ironlock-to-sddm.sh`** — Mirrors Iron Lock settings & wallpaper into `/usr/share/sddm/themes/iron-sddm/`.

### Lock Screen & Login
- **`look-and-feel/org.moughit.ironlock/`** — User-local lock screen with 7 layouts (`Pylon Rounded`, `Pylon Editorial`, `Classic`, `Inverted`, `Stacked`, `Text`, `One`), custom font & weight selector, clock scale, scrim opacity, smart greeting, and stock Plasma 6.8 PAM unlock.
- **`sddm-theme/iron-sddm/`** — Matching Qt6 SDDM login theme (wallpaper `bg.jpg` synced locally via `sync-ironlock-to-sddm.sh`).

### Plasmoids (`plasmoids/` — 14 `org.moughit.*` widgets)
- **`org.moughit.launcher`** — Spotlight-style expandable launcher (`Meta+Space` / `Alt+F1`) with `Kicker.RunnerModel`, Baloo-free document content search, and 8 category tabs.
- **`org.moughit.controlcenter`** — Borderless floating quick settings with inline `Edit Tiles` (`2×1`↔`1×1`), live Wi-Fi SSID & Bluetooth device names, split-tap lists, Pylon sliders, and media card.
- **`org.moughit.pyloncalendar`** — Borderless floating Pylon calendar with `Days`/`Months`/`Years`, circular today pill, and `events.json` hook.
- **`org.moughit.pylonclock`** — 12-lobe M3 Expressive scalloped analog clock synced dynamically to active profile colors.
- **`org.moughit.activeapps`** — Fast cached Material 3 "Active apps" sheet (`active-apps-helper.py --cached`).
- **`org.moughit.smoothdock`** — Smart pinned/open divider, smooth `morphExtent`, hover magnification, and launch bounce.
- **Desktop Widgets**: `org.moughit.mondclock`, `org.moughit.minimalweather` (opens `iron-weather-app`, safe XHR teardown), `org.moughit.irondesktop`, `org.moughit.ironmedia`, `org.moughit.ironnote`, `org.moughit.ironweather`, `org.moughit.animequote`, `org.moughit.rajacard`.

## Requirements
- KDE Plasma 6.8+ (Wayland)
- Python 3, PyGObject (`GTK 4`, `Libadwaita 1`), `pycairo`
- Optional: `kvantum`, `tela-circle-icon-theme-all`, `matugen`, `Inter` font, `plasma6-applets-panel-colorizer`, `ripgrep` / `ripgrep-all` / `poppler`, `ffmpegthumbnailer`

## Download Release (Recommended)
Grab the latest packaged bundle from **[GitHub Releases](https://github.com/moughitlasfar1/iron-studio/releases/latest)**:

```bash
curl -fsSL -o iron-studio.tar.gz "https://github.com/moughitlasfar1/iron-studio/releases/latest/download/iron-studio-v2.0.0.tar.gz"
tar -xzf iron-studio.tar.gz
cd iron-studio-v2.0.0
chmod +x install.sh
./install.sh
```

## Install from Source (User-Local, Zero `sudo`)
```bash
git clone https://github.com/moughitlasfar1/iron-studio.git
cd iron-studio
chmod +x install.sh
./install.sh
```

## Rollback Stock Lock Screen
```bash
rm -rf ~/.local/share/plasma/shells/org.kde.plasma.desktop
```

## License
GPL-3.0-or-later — see [LICENSE](LICENSE).
