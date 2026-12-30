#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_BIN="${HOME}/.local/bin"
LOCAL_APPS="${HOME}/.local/share/applications"
LOCAL_ICONS="${HOME}/.local/share/icons/hicolor/scalable/apps"
LOCAL_PLASMOIDS="${HOME}/.local/share/plasma/plasmoids"
LOCAL_LNF="${HOME}/.local/share/plasma/look-and-feel"

echo "Installing Iron Studio Desktop Suite (user-local, no sudo)..."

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

echo "Done!"
echo "Next steps:"
echo "  1. Reload Plasma:  systemctl --user restart plasma-plasmashell"
echo "  2. Launch Studio:  iron-studio"
echo "  3. (Optional) Apply the Iron Lock screen inside Iron Studio -> Lock Screen."
echo ""
echo "Note: To revert to the stock Plasma lock screen at any time:"
echo "  rm -rf ~/.local/share/plasma/shells/org.kde.plasma.desktop"
