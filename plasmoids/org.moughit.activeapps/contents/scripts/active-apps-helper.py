#!/usr/bin/env python3
"""On-demand DBus helper for org.moughit.activeapps (zero daemon, zero polling)."""
import json
import os
import signal
import subprocess
import sys
from pathlib import Path

try:
    import dbus
except ImportError:
    dbus = None


PROTECTED_COMMS = {
    "plasmashell", "kwin_wayland", "kwin_wayland_wr", "ksmserver",
    "kded6", "dbus-daemon", "dbus-broker", "systemd", "init",
    "pipewire", "wireplumber", "NetworkManager", "xdg-desktop-por",
}

CACHE_FILE = Path.home() / ".cache/moughit-activeapps/cache.json"


def _atomic_write_json(path: Path, data: dict) -> None:
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(".tmp")
        tmp.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        os.replace(tmp, path)
    except Exception:
        pass


def format_uptime(pid: int) -> str:
    try:
        p = Path(f"/proc/{pid}")
        if not p.exists():
            return "Active"
        stat_txt = (p / "stat").read_text(encoding="utf-8", errors="ignore")
        fields = stat_txt.split(")")[-1].split()
        start_ticks = int(fields[19])
        up_sys = float(Path("/proc/uptime").read_text(encoding="utf-8").split()[0])
        hz = float(os.sysconf(os.sysconf_names.get("SC_CLK_TCK", "SC_CLK_TCK")))
        age = max(0, int(up_sys - start_ticks / hz))
        if age >= 86400:
            days = age // 86400
            return f"{days} d"
        if age >= 3600:
            return f"{age // 3600} hr"
        if age >= 60:
            return f"{age // 60} min"
        return f"{age} sec"
    except Exception:
        return "Active"


def get_prop(bus, service: str, path: str, iface: str, prop: str):
    try:
        obj = bus.get_object(service, path)
        pi = dbus.Interface(obj, "org.freedesktop.DBus.Properties")
        return pi.Get(iface, prop, timeout=0.15)
    except Exception:
        return None


def get_sni_props(bus, service: str, path: str) -> tuple[str, str, str]:
    obj = bus.get_object(service, path)
    pi = dbus.Interface(obj, "org.freedesktop.DBus.Properties")
    for iface in ("org.kde.StatusNotifierItem", "org.freedesktop.StatusNotifierItem"):
        try:
            props = pi.GetAll(iface, timeout=0.15)
            return (
                str(props.get("Id", "")),
                str(props.get("Title", "")),
                str(props.get("IconName", "")),
            )
        except Exception:
            continue
    return ("", "", "")


def get_pid(bus, service: str) -> int:
    try:
        obj = bus.get_object("org.freedesktop.DBus", "/org/freedesktop/DBus")
        iface = dbus.Interface(obj, "org.freedesktop.DBus")
        return int(iface.GetConnectionUnixProcessID(service, timeout=0.15))
    except Exception:
        return 0


def list_removable_drives():
    drives = []
    try:
        r = subprocess.run(
            ["lsblk", "-J", "-o", "NAME,LABEL,MOUNTPOINT,RM,SIZE,TRAN,TYPE"],
            capture_output=True, text=True, timeout=0.6,
        )
        if r.returncode != 0:
            return drives
        data = json.loads(r.stdout)

        def walk(nodes, parent_rm=False, parent_tran=""):
            for n in nodes or []:
                rm = bool(n.get("rm")) or parent_rm
                tran = str(n.get("tran") or parent_tran or "").lower()
                ntype = str(n.get("type") or "")
                is_removable = rm or tran == "usb"
                if is_removable and ntype == "part":
                    drives.append({
                        "name": str(n.get("name") or ""),
                        "label": str(n.get("label") or n.get("name") or "Removable Drive"),
                        "size": str(n.get("size") or ""),
                        "mountpoint": str(n.get("mountpoint") or ""),
                    })
                walk(n.get("children"), rm, tran)

        walk(data.get("blockdevices", []))
    except Exception:
        pass
    return drives


def normalize_app(sni_id: str, title: str, icon: str, comm: str, pid: int, uptime: str):
    hay = f"{sni_id} {title} {comm}".lower()

    # Skip internal desktop portal noise
    if "xdg-desktop-portal" in hay or (title.strip().lower() == "remote control" and "xdg-desktop" in comm.lower()):
        return None

    # Ecosystem PC
    if "ecosystem" in hay:
        return {
            "name": "Ecosystem PC",
            "subtitle": uptime,
            "icon": "ecosystem-pc",
            "actionType": "stop",
            "openCmd": "",
            "canStop": pid > 0,
        }

    # Antigravity
    if "antigravity" in hay:
        return {
            "name": "Antigravity",
            "subtitle": uptime,
            "icon": "antigravity",
            "actionType": "stop",
            "openCmd": "",
            "canStop": pid > 0,
        }

    # Cachy-Update
    if "cachy-update" in hay or "arch-update" in hay:
        has_updates = "available" in icon.lower()
        return {
            "name": "Cachy-Update",
            "subtitle": "Updates ready" if has_updates else "Up to date",
            "icon": icon if icon else "system-software-update",
            "actionType": "open",
            "openCmd": "cachy-update",
            "canStop": False,
        }

    display_name = title.strip() or sni_id.strip() or comm.strip() or "Background app"
    # Avoid ugly "tray-icon tray app ..." strings
    if display_name.lower().startswith("tray-icon tray app"):
        display_name = comm.strip().replace("-", " ").title() or "Background app"

    return {
        "name": display_name,
        "subtitle": uptime,
        "icon": icon if icon else "application-x-executable",
        "actionType": "stop",
        "openCmd": "",
        "canStop": pid > 0 and comm not in PROTECTED_COMMS,
    }


def cmd_list():
    apps = []
    seen_pids = set()
    if dbus is not None:
        try:
            bus = dbus.SessionBus()
            raw_items = get_prop(
                bus,
                "org.kde.StatusNotifierWatcher",
                "/StatusNotifierWatcher",
                "org.kde.StatusNotifierWatcher",
                "RegisteredStatusNotifierItems",
            ) or []
            for raw in raw_items:
                item = str(raw).strip()
                if "/" not in item:
                    continue
                service, rest = item.split("/", 1)
                path = "/" + rest
                sni_id, title, icon = get_sni_props(bus, service, path)
                pid = get_pid(bus, service)
                comm = ""
                if pid > 0:
                    try:
                        comm = Path(f"/proc/{pid}/comm").read_text(encoding="utf-8", errors="ignore").strip()
                    except Exception:
                        comm = ""
                uptime = format_uptime(pid) if pid > 0 else "Active"
                norm = normalize_app(sni_id, title, icon, comm, pid, uptime)
                if norm is None:
                    continue
                if pid > 0 and pid in seen_pids:
                    continue
                if pid > 0:
                    seen_pids.add(pid)
                norm.update({
                    "service": service,
                    "path": path,
                    "pid": pid,
                })
                apps.append(norm)
        except Exception:
            pass

    drives = list_removable_drives()
    payload = {"apps": apps, "drives": drives}
    _atomic_write_json(CACHE_FILE, payload)
    print(json.dumps(payload, ensure_ascii=False))


def cmd_cached():
    try:
        if CACHE_FILE.is_file():
            txt = CACHE_FILE.read_text(encoding="utf-8").strip()
            if txt:
                json.loads(txt)
                print(txt)
                return
    except Exception:
        pass
    print('{"apps": [], "drives": []}')


def cmd_activate(service: str, path: str):
    if dbus is None:
        return
    bus = dbus.SessionBus()
    obj = bus.get_object(service, path)
    for iface_name in ("org.kde.StatusNotifierItem", "org.freedesktop.StatusNotifierItem"):
        try:
            iface = dbus.Interface(obj, iface_name)
            iface.Activate(dbus.Int32(0), dbus.Int32(0), timeout=1.0)
            return
        except Exception:
            continue


def cmd_stop(pid_str: str):
    try:
        pid = int(pid_str)
    except ValueError:
        return
    if pid <= 1:
        return
    p = Path(f"/proc/{pid}")
    if not p.exists():
        return
    if p.stat().st_uid != os.getuid():
        return
    comm = (p / "comm").read_text(encoding="utf-8", errors="ignore").strip()
    if comm in PROTECTED_COMMS:
        return
    try:
        os.kill(pid, signal.SIGTERM)
    except ProcessLookupError:
        pass


def main():
    if len(sys.argv) < 2 or sys.argv[1] == "--list":
        cmd_list()
    elif sys.argv[1] == "--cached":
        cmd_cached()
    elif sys.argv[1] == "--activate" and len(sys.argv) >= 4:
        cmd_activate(sys.argv[2], sys.argv[3])
    elif sys.argv[1] == "--stop" and len(sys.argv) >= 3:
        cmd_stop(sys.argv[2])


if __name__ == "__main__":
    main()
