#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_BIN="${HOME}/.local/bin"
LOCAL_APPS="${HOME}/.local/share/applications"
LOCAL_ICONS="${HOME}/.local/share/icons/hicolor/scalable/apps"
LOCAL_PLASMOIDS="${HOME}/.local/share/plasma/plasmoids"
LOCAL_LNF="${HOME}/.local/share/plasma/look-and-feel"
LOCAL_SDDM="${HOME}/.local/share/iron-sddm"

echo "Installing Iron Studio v2.0.0 Desktop Suite (user-local, no sudo)..."

mkdir -p "$LOCAL_BIN" "$LOCAL_APPS" "$LOCAL_ICONS" "$LOCAL_PLASMOIDS" "$LOCAL_LNF"

for f in "$REPO_DIR"/bin/*; do
    [ -f "$f" ] || continue
    install -m 755 "$f" "$LOCAL_BIN/$(basename "$f")"
done

if [ -f "$REPO_DIR/icons/hicolor/scalable/apps/iron-studio.svg" ]; then
    install -m 644 "$REPO_DIR/icons/hicolor/scalable/apps/iron-studio.svg" "$LOCAL_ICONS/iron-studio.svg"
fi

for f in "$REPO_DIR"/applications/*.desktop; do
    [ -f "$f" ] || continue
    sed "s|@LOCAL_BIN@|${LOCAL_BIN}|g" "$f" > "$LOCAL_APPS/$(basename "$f")"
done

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$LOCAL_APPS" >/dev/null 2>&1 || true
fi

for d in "$REPO_DIR"/plasmoids/*; do
    [ -d "$d" ] || continue
    name="$(basename "$d")"
    rm -rf "${LOCAL_PLASMOIDS:?}/${name}"
    cp -a "$d" "$LOCAL_PLASMOIDS/$name"
done

if [ -d "$REPO_DIR/look-and-feel/org.moughit.ironlock" ]; then
    rm -rf "${LOCAL_LNF:?}/org.moughit.ironlock"
    cp -a "$REPO_DIR/look-and-feel/org.moughit.ironlock" "$LOCAL_LNF/org.moughit.ironlock"
fi

if [ -d "$REPO_DIR/sddm-theme/iron-sddm" ]; then
    SAVED_BG=""
    if [ -f "$LOCAL_SDDM/bg.jpg" ]; then
        SAVED_BG="$(mktemp)"
        cp -a "$LOCAL_SDDM/bg.jpg" "$SAVED_BG"
    fi
    rm -rf "${LOCAL_SDDM:?}"
    mkdir -p "$LOCAL_SDDM"
    cp -a "$REPO_DIR/sddm-theme/iron-sddm/"* "$LOCAL_SDDM/"
    if [ -n "$SAVED_BG" ] && [ -f "$SAVED_BG" ]; then
        mv "$SAVED_BG" "$LOCAL_SDDM/bg.jpg"
    fi
fi

echo "Done!"
echo "Next steps:"
echo "  1. Reload Plasma:  systemctl --user restart plasma-plasmashell"
echo "  2. Launch Hub:     iron-settings  (unified Settings, Studio & Dynamic Island hub)"
echo "  3. (Optional) Sync Iron Lock to SDDM:  sudo ~/.local/bin/sync-ironlock-to-sddm.sh"
echo ""
echo "Note: To revert to the stock Plasma lock screen at any time:"
echo "  rm -rf ~/.local/share/plasma/shells/org.kde.plasma.desktop"
