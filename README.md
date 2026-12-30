# Iron Studio — KDE Plasma 6.8 Desktop Suite

A lightweight, blur-free obsidian desktop suite for KDE Plasma 6.8+ (Wayland), built for crisp typography, low GPU/CPU overhead (including open-source `nouveau` / Mesa setups), and clean daily customization.

## Components

### Desktop Apps (`bin/`)
- **`iron-studio`** (GTK4 / Libadwaita / Cairo) — Full GUI profile switcher, dock & top bar controls (`Adw.SpinRow` steppers, tabular value badges, contextual `Adw.Banner`), `matugen` wallpaper palette sync, Widget Surface Studio, **Lock Screen Customizer** with live preview & photo picker, safe 10s auto-revert preview, and backup recovery.
- **`iron-weather-app`** (GTK4 / Libadwaita / Cairo) — Multi-city Open-Meteo weather app with persisted sidebar, 24h smooth spline temperature curve, 7-day aligned thermal range bars, semicircular Sunrise/Sunset arc card, and 15-minute local JSON cache.
- **`iron-mode`** — CLI mode switcher (`standard`, `zen`, `creator`).
- **`iron-palette`** — Keyboard-first command palette (`Super+Shift+I`).
- **`dynamic-island-settings`** — GTK4 live settings launcher for Dynamic Island visibility, shape, blur-free themes, smart greetings, and quick notes.
- **`spotlight-doc-search`** — Fast, Baloo-free document content search helper (uses `rga --rga-adapters=poppler`, falling back to `rg`, plus native stdlib `.docx`/`.odt` zip/XML scanning with a 2s timeout over `~/Documents`, `~/Desktop`, and `~/Downloads`).

### Lock Screen (`look-and-feel/org.moughit.ironlock/`)
- User-local **Iron Lock** theme with **5 layouts** (`Classic`, `Inverted`, `Stacked`, `Text`, `One`), custom font & weight selector (`Inter` default, tight tracking), clock scale, flat RGBA scrim opacity, optional smart greeting, and full stock Plasma 6.8 PAM authentication.

### Plasmoids (`plasmoids/`)
- **`org.moughit.launcher`** — Spotlight-style expandable launcher (`Meta+Space` / `Alt+F1`) with `Kicker.RunnerModel` universal search, **Baloo-free document content search** (`doc <query>` or automatic collapsible **Documents** section for PDF/DOCX/ODT/TXT/MD/CSV/code), and 8 category tabs (`Favorites`, `All`, `Productivity`, `Developing`, `Multimedia`, `Games`, `Social`, `System`).
- **`org.moughit.controlcenter`** — Material 3 / Android-inspired quick settings popup with split-tap Wi-Fi/Bluetooth lists, sliders, and media card.
- **`org.moughit.activeapps`** — Material 3 "Active apps" sheet replacing the stock System Tray expander.
- **`org.moughit.smoothdock`** — Lightweight hover magnification & launch bounce dock enhancements.
- **Desktop Widgets**: `org.moughit.mondclock`, `org.moughit.minimalweather` (opens `iron-weather-app`), `org.moughit.irondesktop`, `org.moughit.ironmedia`, `org.moughit.ironnote`, `org.moughit.ironweather`, `org.moughit.animequote`, `org.moughit.rajacard`.

## Requirements
- KDE Plasma 6.8+ (Wayland)
- Python 3, PyGObject (`GTK 4`, `Libadwaita 1`), `pycairo`
- Optional: `matugen` (wallpaper palette extraction), `Inter` font (`~/.local/share/fonts/Inter/`), `plasma6-applets-panel-colorizer`, `ripgrep` / `ripgrep-all` / `poppler` (for Spotlight PDF/document content search)

## Download Release (Recommended)
Grab the latest packaged bundle from **[GitHub Releases](https://github.com/moughitlasfar1/iron-studio/releases/latest)**:

```bash
curl -fsSL -o iron-studio.tar.gz "https://github.com/moughitlasfar1/iron-studio/releases/latest/download/iron-studio-v1.0.0.tar.gz"
tar -xzf iron-studio.tar.gz
cd iron-studio-v1.0.0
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
