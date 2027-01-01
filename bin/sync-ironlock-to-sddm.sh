#!/usr/bin/env bash
set -euo pipefail

# Sync current Iron Lock settings, active Iron Studio palette, wallpaper, and Inter fonts
# into /usr/share/sddm/themes/iron-sddm and set Current=iron-sddm in /etc/sddm.conf.d/kde_settings.conf.
# Preserves DisplayServer=x11 and French AZERTY Xsetup-fr.sh untouched.

REAL_HOME="$HOME"
if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
    REAL_HOME="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
fi

STAGE_DIR="${REAL_HOME}/.local/share/iron-sddm"
TARGET_DIR="/usr/share/sddm/themes/iron-sddm"
SDDM_CONF="/etc/sddm.conf.d/kde_settings.conf"
FONT_SRC="${REAL_HOME}/.local/share/fonts/Inter"
FONT_DST="/usr/share/fonts/Inter"

if [ ! -d "$STAGE_DIR" ]; then
    echo "ERROR: Missing staged theme directory: $STAGE_DIR" >&2
    exit 1
fi

# Refresh staged theme.conf & wallpaper from live Iron Lock + Iron Studio configs
REAL_HOME="$REAL_HOME" python3 - <<'PY'
import json, os, pathlib, shutil

home = pathlib.Path(os.environ.get("REAL_HOME") or str(pathlib.Path.home()))
stage = home / ".local/share/iron-sddm"
lock_json = home / ".config/moughit-lockscreen.json"
active_prof_file = home / ".config/iron-studio/active-profile"
kscreen_rc = home / ".config/kscreenlockerrc"

cfg = {
    "preset": "classic",
    "fontFamily": "Inter",
    "clockWeight": "Bold",
    "clockScale": 105,
    "scrimOpacity": 51,
    "greetingEnabled": True,
    "accentColor": "#E86F2C",
}
if lock_json.is_file():
    try:
        cfg.update(json.loads(lock_json.read_text(encoding="utf-8")))
    except Exception:
        pass

bg_col, card_col, border_col, text_col, muted_col = "#1A120E", "#261B15", "#3D2B22", "#F5E6D3", "#B8A392"
if active_prof_file.is_file():
    pid = active_prof_file.read_text(encoding="utf-8").strip()
    pf = home / ".config/iron-studio/profiles" / f"{pid}.json"
    if pf.is_file():
        try:
            pd = json.loads(pf.read_text(encoding="utf-8"))
            bg_col = pd.get("surface_bg", bg_col)
            card_col = pd.get("hover_bg", card_col)
            border_col = pd.get("rim_color", border_col)
            text_col = pd.get("text_color", text_col)
            muted_col = pd.get("muted_color", muted_col)
            cfg["accentColor"] = pd.get("accent_color", cfg["accentColor"])
        except Exception:
            pass

conf = (
    "[General]\n"
    "background=bg.jpg\n"
    f"preset={cfg['preset']}\n"
    f"fontFamily={cfg['fontFamily']}\n"
    f"clockWeight={cfg['clockWeight']}\n"
    f"clockScale={cfg['clockScale']}\n"
    f"scrimOpacity={cfg['scrimOpacity']}\n"
    f"greetingEnabled={'true' if cfg.get('greetingEnabled', True) else 'false'}\n"
    f"bgColor={bg_col}\n"
    f"cardColor={card_col}\n"
    f"borderColor={border_col}\n"
    f"accentColor={cfg['accentColor']}\n"
    f"textColor={text_col}\n"
    f"mutedColor={muted_col}\n"
)
(stage / "theme.conf").write_text(conf, encoding="utf-8")

# Copy active wallpaper
wp_path = ""
if kscreen_rc.is_file():
    for ln in kscreen_rc.read_text(encoding="utf-8").splitlines():
        if ln.startswith("Image="):
            wp_path = ln.split("=", 1)[1].strip().removeprefix("file://")
            break
if wp_path and pathlib.Path(wp_path).is_file():
    shutil.copy2(wp_path, stage / "bg.jpg")
    (stage / "bg.jpg").chmod(0o644)
PY

PRIV_CMD=()
if [ "$(id -u)" -eq 0 ]; then
    PRIV_CMD=()
elif [ -t 0 ] && command -v sudo >/dev/null 2>&1; then
    PRIV_CMD=(sudo)
elif command -v pkexec >/dev/null 2>&1; then
    PRIV_CMD=(pkexec)
else
    echo "ERROR: Neither pkexec nor interactive sudo available." >&2
    exit 1
fi

"${PRIV_CMD[@]}" bash -c "
set -euo pipefail
mkdir -p '${TARGET_DIR}'
cp -a '${STAGE_DIR}/.' '${TARGET_DIR}/'
chmod -R a+rX '${TARGET_DIR}'
[ -f '${TARGET_DIR}/bg.jpg' ] && chmod 644 '${TARGET_DIR}/bg.jpg'
if [ -d '${FONT_SRC}' ]; then
    mkdir -p '${FONT_DST}'
    cp -f '${FONT_SRC}'/*.ttf '${FONT_DST}/'
    chmod -R a+rX '${FONT_DST}'
    fc-cache -f '${FONT_DST}' >/dev/null 2>&1 || true
fi
if [ -f '${SDDM_CONF}' ]; then
    cp -a '${SDDM_CONF}' '${SDDM_CONF}.bak-iron'
    python3 -c \"
import pathlib
p = pathlib.Path('${SDDM_CONF}')
lines = p.read_text().splitlines()
out = []
sec = None
set_cur = False
for ln in lines:
    if ln.startswith('['):
        if sec == '[Theme]' and not set_cur:
            out.append('Current=iron-sddm')
            set_cur = True
        sec = ln.strip()
    elif sec == '[Theme]' and ln.startswith('Current='):
        ln = 'Current=iron-sddm'
        set_cur = True
    out.append(ln)
if sec == '[Theme]' and not set_cur:
    out.append('Current=iron-sddm')
p.write_text('\n'.join(out) + '\n')
\"
fi
"
echo "Synced iron-sddm to ${TARGET_DIR} and set Current=iron-sddm in ${SDDM_CONF}."
