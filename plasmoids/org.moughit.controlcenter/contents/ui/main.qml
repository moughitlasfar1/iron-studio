import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.battery as Battery
import org.kde.plasma.private.brightnesscontrolplugin as Brightness
import org.kde.plasma.private.clipboard as Clip
import org.kde.plasma.private.mpris as Mpris
import org.kde.plasma.private.sessions as Sessions
import org.kde.notificationmanager as NotificationManager
import org.kde.bluezqt as BluezQt
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    activationTogglesExpanded: false
    preferredRepresentation: fullRepresentation
    compactRepresentation: null

    property Item buttonItem: null
    property var popupWin: null
    property double _lastToggleMs: 0
    readonly property bool popupOpen: !!(root.popupWin && root.popupWin.visible)

    // === Pylon OS 0.3 / Pixel Material 3 Expressive Palette (Zero Blur, Zero Shaders) ===
    function isLightCol(c) {
        return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) > 0.58
    }

    readonly property string fontFam: Plasmoid.configuration.fontFamily || "Inter"
    readonly property int cardRadius: Math.max(22, Plasmoid.configuration.cornerRadius || 28)
    readonly property int cardRimWidth: Plasmoid.configuration.rimWidth !== undefined ? Plasmoid.configuration.rimWidth : 1
    readonly property bool useAccentIcon: Plasmoid.configuration.accentIcon === true

    readonly property color cRawBg: Plasmoid.configuration.surfaceColor || "#1E1E38"
    readonly property color cBg: Qt.alpha(cRawBg, Plasmoid.configuration.surfaceAlpha || 0.97)
    readonly property color cTile: Plasmoid.configuration.surfaceElevated || (isLightCol(cRawBg) ? Qt.darker(cRawBg, 1.06) : Qt.lighter(cRawBg, 1.32))
    readonly property color cTileHover: isLightCol(cRawBg) ? Qt.darker(cTile, 1.08) : Qt.lighter(cTile, 1.24)
    readonly property color cAccent: Plasmoid.configuration.accentColor || "#B8B4F2"
    readonly property color cAccent2: Plasmoid.configuration.secondaryAccent || "#F2B8D0"
    readonly property color cAccentHover: isLightCol(cAccent) ? Qt.darker(cAccent, 1.08) : Qt.lighter(cAccent, 1.08)
    readonly property color cOnAccent: isLightCol(cAccent) ? "#1E1E38" : "#FFFFFF"
    readonly property color cText: Plasmoid.configuration.textColor || (isLightCol(cRawBg) ? "#2B2520" : "#ECEBFF")
    readonly property color cSubtext: Plasmoid.configuration.mutedColor || (isLightCol(cRawBg) ? "#6E655D" : "#A8A4CC")
    readonly property color cBorder: Qt.alpha(Plasmoid.configuration.rimColor || "#383861", Plasmoid.configuration.rimAlpha !== undefined ? Plasmoid.configuration.rimAlpha : 1.0)
    readonly property color cTileBorder: Qt.alpha(cBorder, 0.72)
    readonly property color cDanger: "#F38BA8"

    Plasmoid.icon: Plasmoid.configuration.panelIcon || "configure"
    toolTipMainText: "Control Center"
    toolTipSubText: notifs.count > 0 ? notifs.count + " notification" + (notifs.count === 1 ? "" : "s") : "Pixel M3 Quick Settings"

    // === View Routing ===
    // "main" | "wifi" | "bluetooth" | "modes" | "notifications" | "power" | "timer"
    property string currentView: "main"
    property int notifTab: 0 // 0 = Notifications, 1 = Clipboard

    readonly property string cfgActiveView: Plasmoid.configuration.activeView || ""
    onCfgActiveViewChanged: {
        if (cfgActiveView === "close") {
            closePopup()
        } else if (cfgActiveView === "main" || cfgActiveView === "wifi" || cfgActiveView === "bluetooth"
            || cfgActiveView === "modes" || cfgActiveView === "timer"
            || cfgActiveView === "notifications" || cfgActiveView === "power" || cfgActiveView === "edit") {
            openPopup(cfgActiveView)
        }
    }

    // === Android 18 Inline Tile Layout Catalog (persisted in Plasmoid.configuration.tileLayoutJson) ===
    readonly property var tileCatalog: [
        { id: "wifi", label: "Wi-Fi", icon: "network-wireless-signal-excellent-symbolic", split: true, defSize: "wide" },
        { id: "modes", label: "Modes", icon: "preferences-desktop-theme-symbolic", split: true, defSize: "wide" },
        { id: "bluetooth", label: "Bluetooth", icon: "network-bluetooth-symbolic", split: true, defSize: "compact" },
        { id: "dnd", label: "DND", icon: "notification-active-symbolic", split: false, defSize: "compact" },
        { id: "caffeine", label: "Caffeine", icon: "chronometer-symbolic", split: false, defSize: "compact" },
        { id: "mute", label: "Mute", icon: "audio-volume-high-symbolic", split: false, defSize: "compact" },
        { id: "capture", label: "Capture", icon: "camera-photo-symbolic", split: false, defSize: "compact" },
        { id: "picker", label: "Picker", icon: "color-picker", split: false, defSize: "compact" },
        { id: "clipboard", label: "Clipboard", icon: "edit-paste-symbolic", split: true, defSize: "compact" },
        { id: "lock", label: "Lock", icon: "system-lock-screen-symbolic", split: false, defSize: "compact" },
        { id: "nightlight", label: "Night Light", icon: "weather-clear-night-symbolic", split: false, defSize: "compact" },
        { id: "timer", label: "Timer", icon: "chronometer-symbolic", split: false, defSize: "compact" },
        { id: "ironstudio", label: "Iron Studio", icon: "document-edit-symbolic", split: false, defSize: "compact" }
    ]

    readonly property var defaultTileLayout: [
        { id: "wifi", size: "wide" },
        { id: "modes", size: "wide" },
        { id: "bluetooth", size: "compact" },
        { id: "dnd", size: "compact" },
        { id: "caffeine", size: "compact" },
        { id: "mute", size: "compact" },
        { id: "capture", size: "compact" },
        { id: "picker", size: "compact" },
        { id: "clipboard", size: "compact" },
        { id: "lock", size: "compact" }
    ]

    property var activeTiles: []

    function loadTileLayout() {
        const raw = String(Plasmoid.configuration.tileLayoutJson || "").trim()
        if (raw.length > 0) {
            try {
                const parsed = JSON.parse(raw)
                if (Array.isArray(parsed) && parsed.length > 0) {
                    const validIds = {}
                    for (let i = 0; i < tileCatalog.length; i++) validIds[tileCatalog[i].id] = true
                    const cleaned = []
                    const seen = {}
                    for (let i = 0; i < parsed.length; i++) {
                        const it = parsed[i]
                        if (it && validIds[it.id] && !seen[it.id]) {
                            seen[it.id] = true
                            cleaned.push({ id: String(it.id), size: it.size === "wide" ? "wide" : "compact" })
                        }
                    }
                    if (cleaned.length > 0) {
                        activeTiles = cleaned
                        return
                    }
                }
            } catch (e) {}
        }
        activeTiles = defaultTileLayout.map(t => ({ id: t.id, size: t.size }))
    }

    function saveTileLayout(arr) {
        activeTiles = arr.slice()
        Plasmoid.configuration.tileLayoutJson = JSON.stringify(activeTiles)
        if (typeof Plasmoid.configuration.writeConfig === "function") {
            Plasmoid.configuration.writeConfig()
        }
    }

    function tileMeta(tid) {
        for (let i = 0; i < tileCatalog.length; i++) {
            if (tileCatalog[i].id === tid) return tileCatalog[i]
        }
        return { id: tid, label: tid, icon: "configure", split: false, defSize: "compact" }
    }

    readonly property var hiddenTiles: {
        const activeIds = {}
        for (let i = 0; i < activeTiles.length; i++) activeIds[activeTiles[i].id] = true
        return tileCatalog.filter(t => !activeIds[t.id])
    }

    function moveTile(idx, delta) {
        const dst = idx + delta
        if (dst < 0 || dst >= activeTiles.length) return
        const arr = activeTiles.slice()
        const tmp = arr[idx]
        arr[idx] = arr[dst]
        arr[dst] = tmp
        saveTileLayout(arr)
    }

    function toggleTileSize(idx) {
        if (idx < 0 || idx >= activeTiles.length) return
        const arr = activeTiles.slice()
        arr[idx] = { id: arr[idx].id, size: arr[idx].size === "wide" ? "compact" : "wide" }
        saveTileLayout(arr)
    }

    function hideTile(idx) {
        if (activeTiles.length <= 1 || idx < 0 || idx >= activeTiles.length) return
        const arr = activeTiles.slice()
        arr.splice(idx, 1)
        saveTileLayout(arr)
    }

    function addTile(tid) {
        const meta = tileMeta(tid)
        const arr = activeTiles.slice()
        arr.push({ id: meta.id, size: meta.defSize || "compact" })
        saveTileLayout(arr)
    }

    function resetTileLayout() {
        saveTileLayout(defaultTileLayout.map(t => ({ id: t.id, size: t.size })))
    }

    function tileIcon(tid) {
        switch (tid) {
        case "wifi": return root.wifiEnabled ? "network-wireless-signal-excellent-symbolic" : "network-wireless-off-symbolic"
        case "modes": return root.layoutMode === "zen" ? "weather-clear-night-symbolic" : "preferences-desktop-theme-symbolic"
        case "bluetooth": return root.btEnabled ? "network-bluetooth-symbolic" : "network-bluetooth-inactive-symbolic"
        case "dnd": return root.dnd ? "notification-disabled-symbolic" : "notification-active-symbolic"
        case "caffeine": return root.caffeineOn ? "preferences-desktop-screensaver-symbolic" : "chronometer-symbolic"
        case "mute": return root.muted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
        case "capture": return "camera-photo-symbolic"
        case "picker": return "color-picker"
        case "clipboard": return "edit-paste-symbolic"
        case "lock": return "system-lock-screen-symbolic"
        case "nightlight": return "weather-clear-night-symbolic"
        case "timer": return "chronometer-symbolic"
        case "ironstudio": return "document-edit-symbolic"
        default: return "configure"
        }
    }

    function tileTitle(tid) {
        switch (tid) {
        case "wifi": return "Wi-Fi"
        case "modes": return "Modes"
        case "bluetooth": return "Bluetooth"
        case "dnd": return "DND"
        case "caffeine": return "Caffeine"
        case "mute": return "Mute"
        case "capture": return "Capture"
        case "picker": return "Picker"
        case "clipboard": return "Clipboard"
        case "lock": return "Lock"
        case "nightlight": return "Night"
        case "timer": return "Timer"
        case "ironstudio": return "Studio"
        default: return tid
        }
    }

    function tileSubtitle(tid) {
        switch (tid) {
        case "wifi": return !root.wifiEnabled ? "Off" : (root.wifiSsid.length > 0 ? root.wifiSsid : "On")
        case "modes": return root.modesSubtitle
        case "bluetooth": return root.btSubtitle
        case "dnd": return root.dnd ? "Muted" : "Off"
        case "caffeine": return root.caffeineOn ? "Awake" : "Off"
        case "mute": return root.muted ? "Muted" : Math.round(root.volume * 100) + "%"
        case "capture": return "Region"
        case "picker": return "Hex"
        case "clipboard": return notifs.count > 0 ? notifs.count + " notif" : "History"
        case "lock": return "Screen"
        case "nightlight": return root.nightLight ? "On" : "Off"
        case "timer": return root.timerRunning ? root.formatCountdown(root.timerRemaining) : "Off"
        case "ironstudio": return "Theme"
        default: return ""
        }
    }

    function tileActive(tid) {
        switch (tid) {
        case "wifi": return root.wifiEnabled
        case "modes": return root.modesActive
        case "bluetooth": return root.btEnabled
        case "dnd": return root.dnd
        case "caffeine": return root.caffeineOn
        case "mute": return root.muted
        case "nightlight": return root.nightLight
        case "timer": return root.timerRunning
        default: return false
        }
    }

    function tilePrimaryAction(tid) {
        switch (tid) {
        case "wifi": root.toggleWifi(); break
        case "modes": {
            const next = root.layoutMode === "zen" ? "standard" : "zen"
            root.layoutMode = next
            exec.run("systemd-run --user --scope \"$HOME/.local/bin/iron-mode\" " + next)
            root.closePopup()
            break
        }
        case "bluetooth": root.toggleBluetooth(); break
        case "dnd": root.toggleDnd(); break
        case "caffeine": root.toggleCaffeine(); break
        case "mute": root.toggleMute(); break
        case "capture": root.closePopup(); exec.run("sh -c 'sleep 0.3 && spectacle -r &'"); break
        case "picker": root.pickColor(); break
        case "clipboard": root.notifTab = 1; root.openView("notifications"); break
        case "lock": root.closePopup(); session.lock(); break
        case "nightlight": root.toggleNightLight(); break
        case "timer": root.openView("timer"); break
        case "ironstudio": exec.run("systemd-run --user --scope \"$HOME/.local/bin/iron-settings\" --section wallpaper"); root.closePopup(); break
        }
    }

    function tileExpandAction(tid) {
        switch (tid) {
        case "wifi": root.openView("wifi"); break
        case "modes": root.openView("modes"); break
        case "bluetooth": root.openView("bluetooth"); break
        case "clipboard": root.notifTab = 1; root.openView("notifications"); break
        case "picker": exec.run("systemd-run --user --scope \"$HOME/.local/bin/iron-settings\" --section wallpaper"); root.closePopup(); break
        case "timer": root.openView("timer"); break
        default: tilePrimaryAction(tid); break
        }
    }

    Component.onCompleted: loadTileLayout()

    function openView(v) {
        currentView = v
        if (v === "wifi") {
            scanWifi()
        } else if (v === "bluetooth") {
            updateBtList()
        }
    }

    // === State Properties ===
    property real volume: 0
    property bool muted: false
    property bool volumeDragging: false
    property bool nightLight: false
    property bool caffeineOn: false

    property bool wifiEnabled: true
    property string wifiSsid: ""
    property bool wifiScanning: false
    property var wifiList: []
    property string wifiError: ""

    property int btTick: 0
    property var btPairedDevices: []
    readonly property bool btEnabled: {
        btTick
        return BluezQt.Manager.bluetoothOperational
    }
    readonly property var btConnectedDevices: {
        btTick
        return BluezQt.Manager.devices.filter(d => d.connected)
    }
    readonly property string btSubtitle: {
        if (!btEnabled) return "Off"
        if (btConnectedDevices.length > 1) return btConnectedDevices.length + " connected"
        if (btConnectedDevices.length === 1) return btConnectedDevices[0].name || "Connected"
        return "On"
    }

    function updateBtList() {
        btTick++
        const paired = BluezQt.Manager.devices.filter(d => d.paired)
        paired.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1
            return String(a.name).localeCompare(String(b.name))
        })
        btPairedDevices = paired
    }

    // === Countdown Timer & Modes ===
    property int timerRemaining: 0
    property bool timerRunning: false
    property int timerPreset: 1500
    property string layoutMode: "standard"

    readonly property bool modesActive: root.layoutMode !== "standard"
    readonly property string modesSubtitle: {
        if (root.layoutMode === "zen") return "Zen"
        if (root.layoutMode === "creator") return "Creator"
        return "Standard"
    }

    function formatCountdown(sec) {
        const m = Math.floor(sec / 60)
        const s = sec % 60
        return String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0")
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        running: root.timerRunning
        onTriggered: {
            if (root.timerRemaining > 1) {
                root.timerRemaining--
            } else {
                root.timerRemaining = 0
                root.timerRunning = false
                exec.run("notify-send -a 'Control Center' 'Timer Finished' 'Your countdown timer has ended.'")
            }
        }
    }

    // === Shell Commands (zero polling while closed) ===
    readonly property string cmdGetVolume: "wpctl get-volume @DEFAULT_AUDIO_SINK@"
    readonly property string cmdGetNight: "qdbus6 org.kde.KWin /org/kde/KWin/NightLight org.freedesktop.DBus.Properties.Get org.kde.KWin.NightLight enabled"
    readonly property string cmdGetWifiRadio: "nmcli radio wifi"
    readonly property string cmdGetActiveConns: "nmcli -t -f NAME,TYPE connection show --active"
    readonly property string cmdScanWifi: "nmcli -t -f ACTIVE,SSID,SIGNAL,SECURITY dev wifi list"
    readonly property string cmdGetIronMode: "cat \"$HOME/.config/iron-studio/active-mode\" \"$HOME/.config/iron-mode.state\" 2>/dev/null | head -n 1 || echo standard"
    readonly property string cmdGetCaffeine: "if [ -f /tmp/iron-caffeine.pid ] && kill -0 \"$(cat /tmp/iron-caffeine.pid 2>/dev/null)\" 2>/dev/null; then echo on; else echo off; fi"

    function normalizeMode(raw) {
        const m = String(raw || "").trim().toLowerCase()
        if (m === "zen" || m === "coding-zen") return "zen"
        if (m === "creator" || m === "midnight-glass") return "creator"
        return "standard"
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        function run(cmd) { connectSource(cmd) }
        onNewData: function (source, data) {
            disconnectSource(source)
            const out = (data["stdout"] || "").trim()
            const exitCode = data["exit code"] ?? 0

            if (source === root.cmdGetVolume) {
                const m = out.match(/Volume:\s*([\d.]+)/)
                if (m && !root.volumeDragging) root.volume = Math.max(0, Math.min(1, parseFloat(m[1])))
                root.muted = out.indexOf("MUTED") !== -1
            } else if (source === root.cmdGetNight) {
                root.nightLight = (out === "true")
            } else if (source === root.cmdGetIronMode) {
                if (out) root.layoutMode = root.normalizeMode(out)
            } else if (source === root.cmdGetCaffeine) {
                root.caffeineOn = (out === "on")
            } else if (source === root.cmdGetWifiRadio) {
                root.wifiEnabled = (out === "enabled")
                if (!root.wifiEnabled) root.wifiSsid = ""
            } else if (source === root.cmdGetActiveConns) {
                let ssid = ""
                const lines = out ? out.split("\n") : []
                for (let i = 0; i < lines.length; i++) {
                    const idx = lines[i].lastIndexOf(":")
                    if (idx < 0) continue
                    const name = lines[i].slice(0, idx)
                    const type = lines[i].slice(idx + 1)
                    if (type === "802-11-wireless" && !ssid) ssid = name
                }
                root.wifiSsid = ssid
            } else if (source === root.cmdScanWifi) {
                root.wifiScanning = false
                root.wifiList = root.parseWifiList(out)
            } else if (source.indexOf("nmcli dev wifi connect ") === 0) {
                if (exitCode !== 0) {
                    root.wifiError = "Password or settings required"
                    exec.run("kcmshell6 kcm_networkmanagement")
                } else {
                    root.wifiError = ""
                    refreshMain()
                    scanWifi()
                }
            } else if (source.indexOf("nmcli radio wifi ") === 0) {
                delayedWifiRefresh.restart()
            }
        }
    }

    function parseWifiList(raw) {
        if (!raw) return []
        const bySsid = {}
        const lines = raw.split("\n")
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim()
            if (!line) continue
            const parts = []
            let buf = ""
            for (let j = 0; j < line.length; j++) {
                if (line[j] === "\\" && j + 1 < line.length) {
                    buf += line[j + 1]
                    j++
                } else if (line[j] === ":") {
                    parts.push(buf)
                    buf = ""
                } else {
                    buf += line[j]
                }
            }
            parts.push(buf)
            if (parts.length < 4) continue
            const active = (parts[0] === "yes")
            const ssid = parts[1].trim()
            const signal = parseInt(parts[2], 10) || 0
            const sec = parts[3].trim()
            if (!ssid) continue
            const prev = bySsid[ssid]
            if (!prev || active || (!prev.active && signal > prev.signal)) {
                bySsid[ssid] = {
                    ssid: ssid,
                    active: active,
                    signal: signal,
                    secured: sec.length > 0 && sec !== "--"
                }
            }
        }
        const arr = Object.keys(bySsid).map(k => bySsid[k])
        arr.sort((a, b) => {
            if (a.active !== b.active) return a.active ? -1 : 1
            return b.signal - a.signal
        })
        return arr
    }

    function shellQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    function refreshMain() {
        exec.run(cmdGetVolume)
        exec.run(cmdGetNight)
        exec.run(cmdGetWifiRadio)
        exec.run(cmdGetActiveConns)
        exec.run(cmdGetIronMode)
        exec.run(cmdGetCaffeine)
        updateBtList()
    }

    function scanWifi() {
        wifiError = ""
        if (!wifiEnabled) {
            wifiList = []
            wifiScanning = false
            return
        }
        wifiScanning = true
        exec.run(cmdScanWifi)
    }

    function toggleWifi() {
        const enable = !wifiEnabled
        wifiEnabled = enable
        if (!enable) {
            wifiSsid = ""
            wifiList = []
        }
        exec.run("nmcli radio wifi " + (enable ? "on" : "off"))
    }

    function connectWifi(ssid) {
        wifiError = ""
        exec.run("nmcli dev wifi connect " + shellQuote(ssid))
    }

    function toggleBluetooth() {
        const enable = !btEnabled
        BluezQt.Manager.bluetoothBlocked = !enable
        BluezQt.Manager.adapters.forEach(a => a.powered = enable)
        delayedBtRefresh.restart()
    }

    function toggleNightLight() {
        const next = !nightLight
        nightLight = next
        exec.run("kreadconfig6 --file kwinrc --group NightColor --key Mode | grep -q . || kwriteconfig6 --notify --file kwinrc --group NightColor --key Mode Constant; "
               + "kwriteconfig6 --notify --file kwinrc --group NightColor --key Active " + (next ? "true" : "false"))
    }

    function toggleDnd() {
        notifSettings.notificationsInhibitedUntil = dnd
            ? new Date(0)
            : new Date(Date.now() + 100 * 365 * 24 * 3600 * 1000)
        notifSettings.save()
    }

    function toggleCaffeine() {
        const next = !caffeineOn
        caffeineOn = next
        if (next) {
            exec.run("sh -c 'rm -f /tmp/iron-caffeine.pid; if command -v systemd-inhibit >/dev/null 2>&1; then systemd-inhibit --what=idle --who=IronControlCenter --why=Caffeine sleep infinity >/dev/null 2>&1 & echo $! > /tmp/iron-caffeine.pid; fi'")
        } else {
            exec.run("sh -c 'if [ -f /tmp/iron-caffeine.pid ]; then kill \"$(cat /tmp/iron-caffeine.pid)\" 2>/dev/null; rm -f /tmp/iron-caffeine.pid; fi'")
        }
    }

    function pickColor() {
        root.closePopup()
        exec.run("sh -c 'c=$(qdbus6 org.kde.KWin /ColorPicker org.kde.kwin.ColorPicker.pick 2>/dev/null | grep -oE \"[0-9]+\" | head -n1); if [ -n \"$c\" ]; then hex=$(printf \"#%06x\" $((c & 0xffffff))); command -v wl-copy >/dev/null 2>&1 && printf \"%s\" \"$hex\" | wl-copy; notify-send -a \"Color Picker\" \"Copied $hex\" \"Color saved to clipboard\"; else systemd-run --user --scope \"$HOME/.local/bin/iron-settings\" --section wallpaper; fi'")
    }

    function setVolume(v) {
        const clamped = Math.max(0, Math.min(1, v))
        root.volume = clamped
        exec.run("wpctl set-volume @DEFAULT_AUDIO_SINK@ " + clamped.toFixed(2))
    }

    function toggleMute() {
        root.muted = !root.muted
        exec.run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
    }

    function wifiSignalIcon(sig) {
        if (sig >= 75) return "network-wireless-signal-excellent-symbolic"
        if (sig >= 50) return "network-wireless-signal-good-symbolic"
        if (sig >= 25) return "network-wireless-signal-ok-symbolic"
        return "network-wireless-signal-weak-symbolic"
    }

    function applyPylonPalette(pid) {
        root.closePopup()
        exec.run("systemd-run --user --scope python3 -c \"import importlib.machinery, importlib.util, pathlib; p=str(pathlib.Path.home()/'.local/bin/iron-studio'); loader=importlib.machinery.SourceFileLoader('iron_studio', p); spec=importlib.util.spec_from_loader('iron_studio', loader); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m); m.ProfileManager.apply_profile('" + pid + "', sync_mode=False)\"")
    }

    // === Reusable Circular Header Button ===
    component HeaderCircleBtn: Rectangle {
        property string iconName: ""
        property string tipText: ""
        property bool active: false
        signal btnClicked()
        Layout.preferredWidth: 34
        Layout.preferredHeight: 34
        radius: 17
        color: active ? root.cAccent : (hcMa.containsMouse ? root.cTileHover : root.cTile)
        border.width: 1
        border.color: active ? "transparent" : root.cTileBorder
        Behavior on color { ColorAnimation { duration: 120 } }
        Kirigami.Icon {
            anchors.centerIn: parent
            source: parent.iconName
            width: 15
            height: 15
            isMask: true
            color: parent.active ? root.cOnAccent : root.cText
        }
        MouseArea {
            id: hcMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.btnClicked()
        }
        PC3.ToolTip { text: parent.tipText; visible: hcMa.containsMouse && parent.tipText.length > 0; delay: 300 }
    }

    // === Reusable Compact Circular Quick Toggle (2x4 Grid, zero gauges) ===
    component CircleToggle: Item {
        id: ct
        property string iconName: ""
        property string label: ""
        property bool active: false
        property bool badgeVisible: false
        signal toggled()
        signal secondaryClicked()

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 68

        onActiveChanged: ctSquash.restart()

        SequentialAnimation {
            id: ctSquash
            ParallelAnimation {
                NumberAnimation { target: ctScale; property: "xScale"; to: 1.09; duration: 75; easing.type: Easing.OutCubic }
                NumberAnimation { target: ctScale; property: "yScale"; to: 0.91; duration: 75; easing.type: Easing.OutCubic }
            }
            ParallelAnimation {
                NumberAnimation { target: ctScale; property: "xScale"; to: 1.0; duration: 170; easing.type: Easing.OutBack }
                NumberAnimation { target: ctScale; property: "yScale"; to: 1.0; duration: 170; easing.type: Easing.OutBack }
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 4

            Rectangle {
                id: circleBody
                Layout.alignment: Qt.AlignHCenter
                width: 48
                height: 48
                radius: ct.active ? 18 : 24
                color: ct.active
                    ? (ctMa.containsMouse ? root.cAccentHover : root.cAccent)
                    : (ctMa.containsMouse ? root.cTileHover : root.cTile)
                border.width: 1
                border.color: ct.active ? "transparent" : root.cTileBorder

                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 120 } }

                transform: Scale {
                    id: ctScale
                    origin.x: circleBody.width / 2
                    origin.y: circleBody.height / 2
                    xScale: ctMa.pressed ? 0.92 : 1.0
                    yScale: ctMa.pressed ? 0.92 : 1.0
                }

                Kirigami.Icon {
                    anchors.centerIn: parent
                    source: ct.iconName
                    width: 20
                    height: 20
                    isMask: true
                    color: ct.active ? root.cOnAccent : root.cText
                }

                Rectangle {
                    visible: ct.badgeVisible
                    width: 9
                    height: 9
                    radius: 4.5
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 5
                    anchors.rightMargin: 5
                    color: root.cAccent2
                    border.width: 1.5
                    border.color: ct.active ? root.cAccent : root.cTile
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: ct.label
                color: ct.active ? root.cText : root.cSubtext
                font.family: root.fontFam
                font.pixelSize: 10
                font.weight: ct.active ? Font.DemiBold : Font.Medium
                elide: Text.ElideRight
            }
        }

        MouseArea {
            id: ctMa
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: function (mouse) {
                if (mouse.button === Qt.RightButton) ct.secondaryClicked()
                else ct.toggled()
            }
        }
    }

    // === ZERO Background Polling When Popup Is Closed ===
    function ensurePopupWindow() {
        if (!root.popupWin && popupWinComponent.status === Component.Ready) {
            root.popupWin = popupWinComponent.createObject(root, {
                visualParent: root.buttonItem || root
            })
        }
        return root.popupWin
    }

    function openPopup(viewName) {
        const win = root.ensurePopupWindow()
        if (!win) return
        if (root.buttonItem) win.visualParent = root.buttonItem
        if (viewName && viewName.length > 0) {
            root.openView(viewName)
        } else if (cfgActiveView && cfgActiveView !== "" && cfgActiveView !== "close") {
            root.openView(cfgActiveView)
        } else {
            root.currentView = "main"
        }
        win.visible = true
        win.requestActivate()
        bgRefreshTimer.restart()
    }

    function closePopup() {
        if (root.popupWin) {
            root.popupWin.visible = false
        }
        root.currentView = "main"
        root.volumeDragging = false
    }

    function togglePopup() {
        const now = Date.now()
        if (now - root._lastToggleMs < 180) return
        root._lastToggleMs = now
        const win = root.ensurePopupWindow()
        if (!win) return
        if (win.visible) root.closePopup()
        else root.openPopup("")
    }

    Connections {
        target: Plasmoid
        function onActivated() {
            root.togglePopup()
        }
    }

    Timer {
        id: warmupTimer
        interval: 1000
        repeat: false
        running: true
        onTriggered: {
            root.ensurePopupWindow()
            root.refreshMain()
        }
    }

    Timer {
        id: bgRefreshTimer
        interval: 25
        repeat: false
        onTriggered: root.refreshMain()
    }

    Component.onDestruction: {
        if (root.popupWin) {
            root.popupWin.visible = false
            root.popupWin.destroy()
            root.popupWin = null
        }
    }

    Timer {
        id: refreshTimer
        interval: 3000
        repeat: true
        running: root.popupOpen
        onTriggered: {
            root.refreshMain()
            if (root.currentView === "bluetooth") root.updateBtList()
        }
    }

    Timer {
        id: delayedWifiRefresh
        interval: 900
        repeat: false
        onTriggered: {
            exec.run(root.cmdGetWifiRadio)
            exec.run(root.cmdGetActiveConns)
            if (root.currentView === "wifi") root.scanWifi()
        }
    }

    Timer {
        id: delayedBtRefresh
        interval: 700
        repeat: false
        onTriggered: root.updateBtList()
    }

    // === Plasma 6.8 Native Data Models ===
    Battery.BatteryControlModel { id: battery }
    Brightness.ScreenBrightnessControl { id: brightness; isSilent: false }
    Sessions.SessionManagement { id: session }
    NotificationManager.Settings { id: notifSettings; live: true }
    readonly property bool dnd: notifSettings.notificationsInhibitedUntil > new Date()

    NotificationManager.Notifications {
        id: notifs
        showExpired: true
        showDismissed: true
        showAddedDuringInhibition: true
        showJobs: false
        showNotifications: true
        groupMode: NotificationManager.Notifications.GroupDisabled
        sortMode: NotificationManager.Notifications.SortByDate
        sortOrder: Qt.DescendingOrder
    }

    Clip.HistoryModel { id: clipModel }

    // === MPRIS Media Player ===
    Mpris.Mpris2Model { id: mprisModel }
    readonly property var player: mprisModel.currentPlayer
    readonly property bool hasMedia: !!player
        && ((player.track || "").length > 0)
        && player.playbackStatus !== Mpris.PlaybackStatus.Stopped
    readonly property bool isPlaying: !!player && player.playbackStatus === Mpris.PlaybackStatus.Playing
    property real mediaPos: 0
    Timer {
        interval: 1000
        repeat: true
        running: root.popupOpen && root.hasMedia && root.isPlaying && root.currentView === "main"
        triggeredOnStart: true
        onTriggered: {
            if (root.player) {
                root.player.updatePosition()
                root.mediaPos = root.player.position || 0
            }
        }
    }
    onPlayerChanged: mediaPos = player ? (player.position || 0) : 0

    // === Panel Trigger Button (clean minimal symbolic icon) ===
    fullRepresentation: Item {
        id: buttonRoot
        Layout.minimumWidth: 26
        Layout.preferredWidth: 28
        Layout.maximumWidth: 34
        Layout.fillHeight: true
        implicitWidth: 28
        implicitHeight: 26

        Component.onCompleted: {
            root.buttonItem = buttonRoot
            if (root.popupWin) root.popupWin.visualParent = buttonRoot
        }
        Component.onDestruction: {
            if (root.buttonItem === buttonRoot) root.buttonItem = null
        }

        Kirigami.Icon {
            anchors.centerIn: parent
            source: Plasmoid.configuration.panelIcon || "configure"
            width: 18
            height: 18
            isMask: true
            color: root.useAccentIcon ? root.cAccent : root.cText
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.togglePopup()
        }
    }

    // === Borderless Floating Rounded Dialog (zero outer square Plasma frame, zero blur/shaders) ===
    Component {
        id: popupWinComponent

        PlasmaCore.Dialog {
            id: popupWin
            visible: false
            location: PlasmaCore.Types.TopEdge
            type: PlasmaCore.Dialog.Normal
            backgroundHints: PlasmaCore.Dialog.NoBackground
            hideOnWindowDeactivate: true
            flags: Qt.WindowStaysOnTopHint

            onVisibleChanged: {
                if (!visible) {
                    root.currentView = "main"
                    root.volumeDragging = false
                }
            }

            mainItem: Item {
                id: fullRoot
                readonly property int targetHeight: Math.min(720, Math.max(220, Math.ceil(mainCol.implicitHeight + 32)))
                implicitWidth: 368
                implicitHeight: targetHeight
                width: 368
                height: targetHeight
                focus: true

                Keys.onEscapePressed: {
                    if (root.currentView !== "main") {
                        root.openView("main")
                    } else {
                        root.closePopup()
                    }
                }

                Rectangle {
                    id: popupFrame
                    anchors.fill: parent
                    radius: root.cardRadius
                    color: root.cBg
                    border.width: root.cardRimWidth
                    border.color: root.cBorder
                    clip: true
                    transformOrigin: Item.TopRight
                    scale: popupWin.visible ? 1.0 : 0.90
                    opacity: popupWin.visible ? 1.0 : 0.0
                    transform: Translate {
                        y: popupWin.visible ? 0 : -6
                        Behavior on y { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    }
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                    Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                    ColumnLayout {
                        id: mainCol
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 16
                        spacing: 12

                // ===== 1. Pylon OS 0.3 Top Mini-Header Bar =====
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    spacing: 8

                    HeaderCircleBtn {
                        iconName: root.currentView === "edit" ? "dialog-ok-apply-symbolic" : "document-edit-symbolic"
                        tipText: root.currentView === "edit" ? "Done editing tiles" : "Edit Quick Tiles"
                        active: root.currentView === "edit"
                        onBtnClicked: root.openView(root.currentView === "edit" ? "main" : "edit")
                    }

                    HeaderCircleBtn {
                        iconName: "preferences-system-symbolic"
                        tipText: "Iron Settings"
                        onBtnClicked: {
                            exec.run("systemd-run --user --scope \"$HOME/.local/bin/iron-settings\"")
                            root.closePopup()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    RowLayout {
                        visible: battery.hasBatteries
                        spacing: 4
                        Kirigami.Icon {
                            source: "battery-" + String(Math.round(battery.percent / 10) * 10).padStart(3, "0")
                                + (battery.pluggedIn ? "-charging" : "") + "-symbolic"
                            Layout.preferredWidth: 15
                            Layout.preferredHeight: 15
                            isMask: true
                            color: battery.percent <= 20 && !battery.pluggedIn ? root.cDanger : root.cSubtext
                        }
                        Text {
                            text: battery.percent + "%"
                            color: root.cText
                            font.family: root.fontFam
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                        }
                    }

                    // Power dropdown pill
                    Rectangle {
                        Layout.preferredHeight: 34
                        Layout.preferredWidth: pwrPillRow.implicitWidth + 18
                        radius: 17
                        color: root.currentView === "power" ? root.cAccent
                            : (pwrPillMa.containsMouse ? root.cTileHover : root.cTile)
                        border.width: 1
                        border.color: root.currentView === "power" ? "transparent" : root.cTileBorder
                        Behavior on color { ColorAnimation { duration: 120 } }

                        RowLayout {
                            id: pwrPillRow
                            anchors.centerIn: parent
                            spacing: 4
                            Kirigami.Icon {
                                source: "system-shutdown-symbolic"
                                Layout.preferredWidth: 15
                                Layout.preferredHeight: 15
                                isMask: true
                                color: root.currentView === "power" ? root.cOnAccent : root.cText
                            }
                            Kirigami.Icon {
                                source: "go-down-symbolic"
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                isMask: true
                                color: root.currentView === "power" ? root.cOnAccent : root.cSubtext
                            }
                        }

                        MouseArea {
                            id: pwrPillMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openView(root.currentView === "power" ? "main" : "power")
                        }
                    }
                }

                // ===== 2A. MAIN PIXEL M3 QUICK SETTINGS VIEW =====
                ColumnLayout {
                    visible: root.currentView === "main"
                    Layout.fillWidth: true
                    spacing: 12

                    // Thick split-gap sliders + far-right circular mode buttons
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Repeater {
                            model: brightness.displays
                            RowLayout {
                                required property string displayName
                                required property int brightness
                                required property int maxBrightness
                                Layout.fillWidth: true
                                spacing: 8

                                PillSlider {
                                    Layout.fillWidth: true
                                    iconName: "brightness-high-symbolic"
                                    trackColor: root.cTile
                                    fillColor: root.cAccent
                                    fgOnFill: root.cOnAccent
                                    textColor: root.cText
                                    borderColor: root.cTileBorder
                                    from: Math.max(1, Math.round(maxBrightness * 0.02))
                                    to: Math.max(1, maxBrightness)
                                    value: brightness
                                    onMoved: function (newVal) {
                                        root.brightnessObj.setBrightness(displayName, Math.round(newVal))
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 44
                                    Layout.preferredHeight: 44
                                    radius: 22
                                    color: root.nightLight ? root.cAccent : (autoBrMa.containsMouse ? root.cTileHover : root.cTile)
                                    border.width: 1
                                    border.color: root.nightLight ? "transparent" : root.cTileBorder
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        source: "weather-clear-night-symbolic"
                                        width: 18; height: 18
                                        isMask: true
                                        color: root.nightLight ? root.cOnAccent : root.cText
                                    }
                                    MouseArea {
                                        id: autoBrMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.toggleNightLight()
                                    }
                                    PC3.ToolTip { text: root.nightLight ? "Night Light: On" : "Night Light: Off"; visible: autoBrMa.containsMouse; delay: 300 }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            PillSlider {
                                id: volSlider
                                Layout.fillWidth: true
                                iconName: root.muted
                                    ? "audio-volume-muted-symbolic"
                                    : (root.volume > 0.66 ? "audio-volume-high-symbolic"
                                    : (root.volume > 0.33 ? "audio-volume-medium-symbolic" : "audio-volume-low-symbolic"))
                                iconClickable: true
                                muted: root.muted
                                trackColor: root.cTile
                                fillColor: root.cAccent
                                fgOnFill: root.cOnAccent
                                textColor: root.cText
                                borderColor: root.cTileBorder
                                from: 0
                                to: 1
                                value: root.volume
                                onIconClicked: root.toggleMute()
                                onMoved: function (newVal) {
                                    root.volumeDragging = true
                                    root.setVolume(newVal)
                                    volDragReset.restart()
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 44
                                Layout.preferredHeight: 44
                                radius: 22
                                color: eqMa.containsMouse ? root.cTileHover : root.cTile
                                border.width: 1
                                border.color: root.cTileBorder
                                Behavior on color { ColorAnimation { duration: 120 } }
                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        source: "view-media-equalizer"
                                        width: 18; height: 18
                                        isMask: true
                                        color: root.cText
                                    }
                                MouseArea {
                                    id: eqMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        exec.run("sh -c 'if command -v pavucontrol >/dev/null 2>&1; then pavucontrol; else kcmshell6 kcm_pulseaudio; fi'")
                                        root.closePopup()
                                    }
                                }
                                PC3.ToolTip { text: "Audio Mixer"; visible: eqMa.containsMouse; delay: 300 }
                            }
                        }
                    }

                    // Unified Android 18 Dynamic 4-column Tile Grid (2x1 wide pills + 1x1 compact circles)
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        columnSpacing: 8
                        rowSpacing: 10

                        Repeater {
                            model: root.activeTiles

                            Item {
                                id: tileSlot
                                required property var modelData
                                readonly property string tid: modelData.id
                                readonly property bool isWide: modelData.size === "wide"
                                readonly property bool useSecondary: tid === "modes"
                                readonly property color activeCol: useSecondary ? root.cAccent2 : root.cAccent
                                readonly property color activeHoverCol: useSecondary ? Qt.lighter(root.cAccent2, 1.06) : root.cAccentHover
                                readonly property color activeFg: root.isLightCol(activeCol) ? "#1E1E38" : "#FFFFFF"

                                Layout.fillWidth: true
                                Layout.columnSpan: isWide ? 2 : 1
                                Layout.preferredWidth: isWide ? 170 : 80
                                Layout.preferredHeight: isWide ? 60 : 68
                                implicitHeight: isWide ? 60 : 68

                                SplitTile {
                                    anchors.fill: parent
                                    visible: tileSlot.isWide
                                    iconName: root.tileIcon(tileSlot.tid)
                                    title: root.tileTitle(tileSlot.tid)
                                    subtitle: root.tileSubtitle(tileSlot.tid)
                                    active: root.tileActive(tileSlot.tid)
                                    activeColor: tileSlot.activeCol
                                    activeHoverColor: tileSlot.activeHoverCol
                                    inactiveColor: root.cTile
                                    inactiveHoverColor: root.cTileHover
                                    borderColor: root.cTileBorder
                                    fgOnActive: tileSlot.activeFg
                                    textColor: root.cText
                                    subtextColor: root.cSubtext
                                    onToggleClicked: root.tilePrimaryAction(tileSlot.tid)
                                    onExpandClicked: root.tileExpandAction(tileSlot.tid)
                                }

                                CircleToggle {
                                    anchors.fill: parent
                                    visible: !tileSlot.isWide
                                    iconName: root.tileIcon(tileSlot.tid)
                                    label: root.tileTitle(tileSlot.tid)
                                    active: root.tileActive(tileSlot.tid)
                                    badgeVisible: tileSlot.tid === "clipboard" && notifs.count > 0
                                    onToggled: root.tilePrimaryAction(tileSlot.tid)
                                    onSecondaryClicked: root.tileExpandAction(tileSlot.tid)
                                }
                            }
                        }
                    }

                    // Compact Media Player Card (auto-hides when nothing playing)
                    Rectangle {
                        visible: root.hasMedia
                        Layout.fillWidth: true
                        implicitHeight: mediaCol.implicitHeight + 18
                        radius: 22
                        color: root.cTile
                        border.width: 1
                        border.color: root.cTileBorder

                        ColumnLayout {
                            id: mediaCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 42
                                    Layout.preferredHeight: 42
                                    radius: 14
                                    color: root.cTileHover
                                    clip: true

                                    Image {
                                        id: artImg
                                        anchors.fill: parent
                                        source: root.player ? (root.player.artUrl || "") : ""
                                        fillMode: Image.PreserveAspectCrop
                                        visible: source !== "" && status === Image.Ready
                                    }

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        source: root.player ? (root.player.iconName || "audio-x-generic") : "audio-x-generic"
                                        width: 20
                                        height: 20
                                        visible: !artImg.visible
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.player ? (root.player.track || "Unknown Track") : ""
                                        color: root.cText
                                        font.family: root.fontFam
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.player ? (root.player.artist || root.player.identity || "") : ""
                                        color: root.cSubtext
                                        font.family: root.fontFam
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                }

                                RowLayout {
                                    spacing: 4

                                    Rectangle {
                                        Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 14
                                        color: prevMa.containsMouse ? root.cTileHover : "transparent"
                                        Kirigami.Icon {
                                            anchors.centerIn: parent; source: "media-skip-backward-symbolic"
                                            width: 14; height: 14; isMask: true; color: root.cText
                                        }
                                        MouseArea {
                                            id: prevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.player) root.player.Previous()
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 12
                                        color: ppMa.containsMouse ? root.cAccentHover : root.cAccent
                                        Kirigami.Icon {
                                            anchors.centerIn: parent
                                            source: root.isPlaying ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                                            width: 16; height: 16; isMask: true; color: root.cOnAccent
                                        }
                                        MouseArea {
                                            id: ppMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.player) root.player.PlayPause()
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 14
                                        color: nextMa.containsMouse ? root.cTileHover : "transparent"
                                        Kirigami.Icon {
                                            anchors.centerIn: parent; source: "media-skip-forward-symbolic"
                                            width: 14; height: 14; isMask: true; color: root.cText
                                        }
                                        MouseArea {
                                            id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.player) root.player.Next()
                                        }
                                    }
                                }
                            }

                            Item {
                                visible: !!root.player && (root.player.length || 0) > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: 8

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width; height: 4; radius: 2
                                    color: Qt.alpha(root.cText, 0.14)
                                    Rectangle {
                                        height: parent.height; radius: 2; color: root.cAccent
                                        width: {
                                            const len = root.player ? (root.player.length || 1) : 1
                                            return parent.width * Math.max(0, Math.min(1, root.mediaPos / len))
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !!root.player && root.player.canSeek
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function (mouse) {
                                        if (!root.player) return
                                        const f = Math.max(0, Math.min(1, mouse.x / width))
                                        root.player.position = f * root.player.length
                                        root.mediaPos = f * root.player.length
                                    }
                                }
                            }
                        }
                    }
                }

                // ===== 2B. INLINE ANDROID 18 TILE EDITOR VIEW =====
                ColumnLayout {
                    visible: root.currentView === "edit"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        HeaderCircleBtn { iconName: "go-previous-symbolic"; onBtnClicked: root.openView("main") }
                        Text { Layout.fillWidth: true; text: "Edit Tiles"; color: root.cText; font.family: root.fontFam; font.pixelSize: 14; font.weight: Font.Bold }
                        Rectangle {
                            Layout.preferredHeight: 30; Layout.preferredWidth: 56; radius: 15
                            color: erMa.containsMouse ? root.cTileHover : root.cTile
                            border.width: 1; border.color: root.cTileBorder
                            Text { anchors.centerIn: parent; text: "Reset"; color: root.cText; font.pixelSize: 11; font.weight: Font.DemiBold }
                            MouseArea { id: erMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.resetTileLayout() }
                        }
                        Rectangle {
                            Layout.preferredHeight: 30; Layout.preferredWidth: 56; radius: 15
                            color: edMa.containsMouse ? root.cAccentHover : root.cAccent
                            Text { anchors.centerIn: parent; text: "Done"; color: root.cOnAccent; font.pixelSize: 11; font.weight: Font.Bold }
                            MouseArea { id: edMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openView("main") }
                        }
                    }

                    Text { text: "Active Tiles (reorder or resize 2×1 ↔ 1×1)"; color: root.cSubtext; font.pixelSize: 10; font.weight: Font.DemiBold }

                    ListView {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(268, Math.max(96, root.activeTiles.length * 42))
                        model: root.activeTiles
                        spacing: 4
                        clip: true
                        delegate: Rectangle {
                            required property int index
                            required property var modelData
                            readonly property var meta: root.tileMeta(modelData.id)
                            width: ListView.view.width
                            height: 38
                            radius: 13
                            color: root.cTile
                            border.width: 1
                            border.color: root.cTileBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 6

                                Kirigami.Icon {
                                    source: meta.icon
                                    Layout.preferredWidth: 16; Layout.preferredHeight: 16
                                    isMask: true; color: root.cAccent
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: meta.label
                                    color: root.cText
                                    font.family: root.fontFam
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                                Rectangle {
                                    Layout.preferredWidth: 38; Layout.preferredHeight: 24; radius: 12
                                    color: modelData.size === "wide" ? root.cAccent : root.cBg
                                    border.width: 1; border.color: modelData.size === "wide" ? "transparent" : root.cTileBorder
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.size === "wide" ? "2×1" : "1×1"
                                        color: modelData.size === "wide" ? root.cOnAccent : root.cText
                                        font.pixelSize: 10; font.weight: Font.Bold
                                    }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleTileSize(index) }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: 12
                                    color: upMa.containsMouse ? root.cTileHover : "transparent"
                                    opacity: index > 0 ? 1.0 : 0.3
                                    Text { anchors.centerIn: parent; text: "↑"; color: root.cText; font.pixelSize: 12 }
                                    MouseArea { id: upMa; anchors.fill: parent; enabled: index > 0; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.moveTile(index, -1) }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: 12
                                    color: dnMa.containsMouse ? root.cTileHover : "transparent"
                                    opacity: index < root.activeTiles.length - 1 ? 1.0 : 0.3
                                    Text { anchors.centerIn: parent; text: "↓"; color: root.cText; font.pixelSize: 12 }
                                    MouseArea { id: dnMa; anchors.fill: parent; enabled: index < root.activeTiles.length - 1; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.moveTile(index, 1) }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: 12
                                    color: rmMa.containsMouse ? Qt.alpha(root.cDanger, 0.22) : "transparent"
                                    opacity: root.activeTiles.length > 1 ? 1.0 : 0.3
                                    Text { anchors.centerIn: parent; text: "−"; color: root.cDanger; font.pixelSize: 14; font.weight: Font.Bold }
                                    MouseArea { id: rmMa; anchors.fill: parent; enabled: root.activeTiles.length > 1; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.hideTile(index) }
                                }
                            }
                        }
                    }

                    Text { visible: root.hiddenTiles.length > 0; text: "Add Tiles"; color: root.cSubtext; font.pixelSize: 10; font.weight: Font.DemiBold }

                    Flow {
                        visible: root.hiddenTiles.length > 0
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: root.hiddenTiles
                            Rectangle {
                                required property var modelData
                                height: 30
                                width: addRow.implicitWidth + 20
                                radius: 15
                                color: addMa.containsMouse ? root.cTileHover : root.cTile
                                border.width: 1; border.color: root.cTileBorder
                                RowLayout {
                                    id: addRow; anchors.centerIn: parent; spacing: 5
                                    Text { text: "+"; color: root.cAccent; font.pixelSize: 13; font.weight: Font.Bold }
                                    Text { text: modelData.label; color: root.cText; font.pixelSize: 11; font.weight: Font.Medium }
                                }
                                MouseArea { id: addMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.addTile(modelData.id) }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 34; radius: 17
                        color: stMa.containsMouse ? root.cTileHover : root.cTile
                        border.width: 1; border.color: root.cTileBorder
                        RowLayout {
                            anchors.centerIn: parent; spacing: 6
                            Kirigami.Icon { source: "preferences-desktop-theme-symbolic"; Layout.preferredWidth: 14; Layout.preferredHeight: 14; isMask: true; color: root.cAccent }
                            Text { text: "Open Iron Settings"; color: root.cText; font.pixelSize: 11; font.weight: Font.DemiBold }
                        }
                        MouseArea { id: stMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { exec.run("systemd-run --user --scope \"$HOME/.local/bin/iron-settings\" --section wallpaper"); root.closePopup() } }
                    }
                }

                // ===== 2C. INLINE MODES & PYLON PALETTE SWITCHER =====
                ColumnLayout {
                    visible: root.currentView === "modes"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        HeaderCircleBtn { iconName: "go-previous-symbolic"; onBtnClicked: root.openView("main") }
                        Text { Layout.fillWidth: true; text: "Modes & Palette"; color: root.cText; font.family: root.fontFam; font.pixelSize: 14; font.weight: Font.Bold }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: [
                                { id: "standard", label: "Standard" },
                                { id: "zen", label: "Zen" },
                                { id: "creator", label: "Creator" }
                            ]
                            Rectangle {
                                required property var modelData
                                readonly property bool selected: root.layoutMode === modelData.id
                                Layout.fillWidth: true
                                Layout.preferredHeight: 38
                                radius: 19
                                color: selected ? root.cAccent : (mdMa.containsMouse ? root.cTileHover : root.cTile)
                                border.width: 1
                                border.color: selected ? "transparent" : root.cTileBorder
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: selected ? root.cOnAccent : root.cText
                                    font.family: root.fontFam
                                    font.pixelSize: 12
                                    font.weight: selected ? Font.Bold : Font.Medium
                                }
                                MouseArea {
                                    id: mdMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.layoutMode = modelData.id
                                        exec.run("systemd-run --user --scope \"$HOME/.local/bin/iron-mode\" " + modelData.id)
                                        root.closePopup()
                                    }
                                }
                            }
                        }
                    }

                    Text { text: "Pylon Expressive Palettes"; color: root.cSubtext; font.family: root.fontFam; font.pixelSize: 11; font.weight: Font.DemiBold }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 8
                        rowSpacing: 8
                        Repeater {
                            model: [
                                { id: "pylon-lavender", name: "Lavender", bg: "#1E1E38", acc: "#B8B4F2" },
                                { id: "pylon-teal", name: "Teal", bg: "#0D383D", acc: "#72E5EF" },
                                { id: "pylon-berry", name: "Berry", bg: "#4A2029", acc: "#F6B0BB" },
                                { id: "pylon-garden", name: "Garden", bg: "#F5F1EC", acc: "#6D6257" }
                            ]
                            Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 46
                                radius: 18
                                color: plMa.containsMouse ? root.cTileHover : root.cTile
                                border.width: 1
                                border.color: root.cTileBorder
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 8
                                    Rectangle {
                                        width: 22; height: 22; radius: 11
                                        color: modelData.bg
                                        border.width: 3; border.color: modelData.acc
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.name
                                        color: root.cText
                                        font.family: root.fontFam
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                }
                                MouseArea {
                                    id: plMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.applyPylonPalette(modelData.id)
                                }
                            }
                        }
                    }

                    QuickTile {
                        Layout.fillWidth: true
                        implicitHeight: 44
                        iconName: "chronometer-symbolic"
                        title: root.timerRunning ? "Timer (" + root.formatCountdown(root.timerRemaining) + ")" : "Countdown Timer"
                        active: root.timerRunning
                        activeColor: root.cAccent
                        inactiveColor: root.cTile
                        inactiveHoverColor: root.cTileHover
                        borderColor: root.cTileBorder
                        fgOnActive: root.cOnAccent
                        textColor: root.cText
                        subtextColor: root.cSubtext
                        onClicked: root.openView("timer")
                    }
                }

                // ===== 2C. INLINE WI-FI NETWORKS VIEW =====
                ColumnLayout {
                    visible: root.currentView === "wifi"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        HeaderCircleBtn { iconName: "go-previous-symbolic"; onBtnClicked: root.openView("main") }
                        Text { Layout.fillWidth: true; text: "Wi-Fi Networks"; color: root.cText; font.family: root.fontFam; font.pixelSize: 14; font.weight: Font.Bold }
                        HeaderCircleBtn { iconName: "view-refresh-symbolic"; onBtnClicked: root.scanWifi() }
                        Rectangle {
                            Layout.preferredWidth: 46; Layout.preferredHeight: 26; radius: 13
                            color: root.wifiEnabled ? root.cAccent : root.cTile
                            border.width: 1; border.color: root.wifiEnabled ? "transparent" : root.cTileBorder
                            Rectangle {
                                width: 18; height: 18; radius: 9
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.wifiEnabled ? parent.width - width - 4 : 4
                                color: root.wifiEnabled ? root.cOnAccent : root.cSubtext
                                Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleWifi() }
                        }
                    }

                    Text { visible: root.wifiError.length > 0; text: root.wifiError; color: root.cDanger; font.pixelSize: 11 }

                    Rectangle {
                        visible: !root.wifiEnabled || root.wifiList.length === 0
                        Layout.fillWidth: true; Layout.preferredHeight: 76; radius: 18; color: root.cTile
                        Text {
                            anchors.centerIn: parent
                            text: !root.wifiEnabled ? "Wi-Fi is turned off" : (root.wifiScanning ? "Scanning…" : "No networks found")
                            color: root.cSubtext; font.pixelSize: 12
                        }
                    }

                    ListView {
                        visible: root.wifiEnabled && root.wifiList.length > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(250, Math.max(100, root.wifiList.length * 50))
                        model: root.wifiList
                        spacing: 6; clip: true
                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width; height: 44; radius: 16
                            color: modelData.active ? (wfMa.containsMouse ? root.cAccentHover : root.cAccent) : (wfMa.containsMouse ? root.cTileHover : root.cTile)
                            border.width: 1; border.color: modelData.active ? "transparent" : root.cTileBorder
                            readonly property color fg: modelData.active ? root.cOnAccent : root.cText
                            readonly property color fgSub: modelData.active ? Qt.alpha(root.cOnAccent, 0.78) : root.cSubtext
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                                Kirigami.Icon { source: root.wifiSignalIcon(modelData.signal); Layout.preferredWidth: 18; Layout.preferredHeight: 18; isMask: true; color: fg }
                                Text { Layout.fillWidth: true; text: modelData.ssid; color: fg; font.pixelSize: 13; font.weight: modelData.active ? Font.Bold : Font.Medium; elide: Text.ElideRight }
                                Kirigami.Icon { visible: modelData.secured; source: "lock-symbolic"; Layout.preferredWidth: 13; Layout.preferredHeight: 13; isMask: true; color: fgSub }
                                Text { text: modelData.active ? "Connected" : modelData.signal + "%"; color: fgSub; font.pixelSize: 11; font.features: ({ "tnum": 1 }) }
                            }
                            MouseArea { id: wfMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (!modelData.active) root.connectWifi(modelData.ssid) }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 38; radius: 16
                        color: wfSetMa.containsMouse ? root.cTileHover : root.cTile; border.width: 1; border.color: root.cTileBorder
                        RowLayout {
                            anchors.centerIn: parent; spacing: 6
                            Kirigami.Icon { source: "preferences-system-symbolic"; width: 14; height: 14; isMask: true; color: root.cText }
                            Text { text: "Network Settings"; color: root.cText; font.pixelSize: 12; font.weight: Font.Medium }
                        }
                        MouseArea { id: wfSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { exec.run("kcmshell6 kcm_networkmanagement"); root.closePopup() } }
                    }
                }

                // ===== 2D. INLINE BLUETOOTH DEVICES VIEW =====
                ColumnLayout {
                    visible: root.currentView === "bluetooth"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        HeaderCircleBtn { iconName: "go-previous-symbolic"; onBtnClicked: root.openView("main") }
                        Text { Layout.fillWidth: true; text: "Bluetooth Devices"; color: root.cText; font.family: root.fontFam; font.pixelSize: 14; font.weight: Font.Bold }
                        Rectangle {
                            Layout.preferredWidth: 46; Layout.preferredHeight: 26; radius: 13
                            color: root.btEnabled ? root.cAccent : root.cTile
                            border.width: 1; border.color: root.btEnabled ? "transparent" : root.cTileBorder
                            Rectangle {
                                width: 18; height: 18; radius: 9; anchors.verticalCenter: parent.verticalCenter
                                x: root.btEnabled ? parent.width - width - 4 : 4
                                color: root.btEnabled ? root.cOnAccent : root.cSubtext
                                Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleBluetooth() }
                        }
                    }

                    Rectangle {
                        visible: !root.btEnabled || root.btPairedDevices.length === 0
                        Layout.fillWidth: true; Layout.preferredHeight: 76; radius: 18; color: root.cTile
                        Text { anchors.centerIn: parent; text: !root.btEnabled ? "Bluetooth is turned off" : "No paired devices"; color: root.cSubtext; font.pixelSize: 12 }
                    }

                    ListView {
                        visible: root.btEnabled && root.btPairedDevices.length > 0
                        Layout.fillWidth: true; Layout.preferredHeight: Math.min(250, Math.max(100, root.btPairedDevices.length * 52))
                        model: root.btPairedDevices; spacing: 6; clip: true
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isConnected: !!(modelData && modelData.connected)
                            width: ListView.view.width; height: 46; radius: 16
                            color: isConnected ? (btMa.containsMouse ? root.cAccentHover : root.cAccent) : (btMa.containsMouse ? root.cTileHover : root.cTile)
                            border.width: 1; border.color: isConnected ? "transparent" : root.cTileBorder
                            readonly property color fg: isConnected ? root.cOnAccent : root.cText
                            readonly property color fgSub: isConnected ? Qt.alpha(root.cOnAccent, 0.78) : root.cSubtext
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                                Kirigami.Icon { source: (modelData && modelData.icon) ? modelData.icon : "network-bluetooth-symbolic"; Layout.preferredWidth: 20; Layout.preferredHeight: 20; isMask: true; color: fg }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { Layout.fillWidth: true; text: modelData ? (modelData.name || modelData.address || "Device") : ""; color: fg; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                    Text { Layout.fillWidth: true; text: isConnected ? "Connected · Tap to disconnect" : "Paired · Tap to connect"; color: fgSub; font.pixelSize: 11 }
                                }
                            }
                            MouseArea {
                                id: btMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { if (!modelData) return; if (modelData.connected) modelData.disconnectFromDevice(); else modelData.connectToDevice(); delayedBtRefresh.restart() }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 38; radius: 16
                        color: btSetMa.containsMouse ? root.cTileHover : root.cTile; border.width: 1; border.color: root.cTileBorder
                        RowLayout {
                            anchors.centerIn: parent; spacing: 6
                            Kirigami.Icon { source: "list-add-symbolic"; width: 14; height: 14; isMask: true; color: root.cText }
                            Text { text: "Bluetooth Settings"; color: root.cText; font.pixelSize: 12; font.weight: Font.Medium }
                        }
                        MouseArea { id: btSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { exec.run("kcmshell6 kcm_bluetooth"); root.closePopup() } }
                    }
                }

                // ===== 2E. INLINE NOTIFICATIONS + CLIPBOARD VIEW =====
                ColumnLayout {
                    visible: root.currentView === "notifications"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        HeaderCircleBtn { iconName: "go-previous-symbolic"; onBtnClicked: root.openView("main") }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 34; radius: 17; color: root.cTile
                            RowLayout {
                                anchors.fill: parent; anchors.margins: 3; spacing: 3
                                Rectangle {
                                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 14
                                    color: root.notifTab === 0 ? root.cAccent : "transparent"
                                    Text { anchors.centerIn: parent; text: "Notifs" + (notifs.count > 0 ? " (" + notifs.count + ")" : ""); font.pixelSize: 12; font.weight: Font.DemiBold; color: root.notifTab === 0 ? root.cOnAccent : root.cSubtext }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.notifTab = 0 }
                                }
                                Rectangle {
                                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 14
                                    color: root.notifTab === 1 ? root.cAccent : "transparent"
                                    Text { anchors.centerIn: parent; text: "Clipboard"; font.pixelSize: 12; font.weight: Font.DemiBold; color: root.notifTab === 1 ? root.cOnAccent : root.cSubtext }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.notifTab = 1 }
                                }
                            }
                        }
                        Rectangle {
                            visible: root.notifTab === 0 ? notifs.count > 0 : clipModel.count > 0
                            Layout.preferredHeight: 34; Layout.preferredWidth: 54; radius: 17
                            color: clrMa.containsMouse ? root.cTileHover : root.cTile
                            Text { anchors.centerIn: parent; text: "Clear"; color: root.cText; font.pixelSize: 11; font.weight: Font.DemiBold }
                            MouseArea {
                                id: clrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.notifTab === 0) { for (let i = notifs.count - 1; i >= 0; i--) notifs.close(notifs.index(i, 0)) }
                                    else clipModel.clearHistory()
                                }
                            }
                        }
                    }

                    Item {
                        visible: root.notifTab === 0
                        Layout.fillWidth: true; Layout.preferredHeight: 240
                        Text { anchors.centerIn: parent; visible: notifs.count === 0; text: root.dnd ? "Do Not Disturb is active" : "All caught up"; color: root.cSubtext; font.pixelSize: 13 }
                        ListView {
                            anchors.fill: parent; visible: notifs.count > 0; model: notifs; spacing: 6; clip: true
                            delegate: Rectangle {
                                required property int index
                                required property string summary
                                required property string body
                                required property string applicationName
                                width: ListView.view.width; implicitHeight: nCol.implicitHeight + 16; radius: 16
                                color: root.cTile; border.width: 1; border.color: root.cTileBorder
                                ColumnLayout {
                                    id: nCol; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 10; spacing: 2
                                    RowLayout {
                                        Text { Layout.fillWidth: true; text: summary || applicationName; color: root.cText; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                        Text {
                                            text: "✕"; color: root.cSubtext; font.pixelSize: 11
                                            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: notifs.close(notifs.index(index, 0)) }
                                        }
                                    }
                                    Text { Layout.fillWidth: true; visible: body.length > 0; text: body; textFormat: Text.StyledText; color: root.cSubtext; font.pixelSize: 11; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                                }
                            }
                        }
                    }

                    Item {
                        visible: root.notifTab === 1
                        Layout.fillWidth: true; Layout.preferredHeight: 240
                        Text { anchors.centerIn: parent; visible: clipModel.count === 0; text: "Clipboard is empty"; color: root.cSubtext; font.pixelSize: 13 }
                        ListView {
                            anchors.fill: parent; visible: clipModel.count > 0; model: clipModel; spacing: 6; clip: true
                            delegate: Rectangle {
                                required property int index
                                required property string display
                                required property var uuid
                                width: ListView.view.width; height: 42; radius: 14
                                color: cMa.containsMouse ? root.cTileHover : root.cTile; border.width: 1; border.color: index === 0 ? root.cAccent : root.cTileBorder
                                Text { anchors.fill: parent; anchors.margins: 10; verticalAlignment: Text.AlignVCenter; text: display.trim().replace(/\s+/g, " ").slice(0, 120); color: root.cText; font.pixelSize: 12; elide: Text.ElideRight }
                                MouseArea { id: cMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: clipModel.moveToTop(uuid) }
                            }
                        }
                    }
                }

                // ===== 2F. INLINE POWER MENU VIEW =====
                ColumnLayout {
                    visible: root.currentView === "power"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        HeaderCircleBtn { iconName: "go-previous-symbolic"; onBtnClicked: root.openView("main") }
                        Text { text: "Power"; color: root.cText; font.family: root.fontFam; font.pixelSize: 14; font.weight: Font.Bold }
                    }

                    GridLayout {
                        Layout.fillWidth: true; columns: 2; columnSpacing: 10; rowSpacing: 10
                        QuickTile { Layout.fillWidth: true; Layout.preferredWidth: 1; iconName: "system-lock-screen-symbolic"; title: "Lock"; inactiveColor: root.cTile; inactiveHoverColor: root.cTileHover; borderColor: root.cTileBorder; textColor: root.cText; subtextColor: root.cSubtext; onClicked: { root.closePopup(); session.lock() } }
                        QuickTile { Layout.fillWidth: true; Layout.preferredWidth: 1; iconName: "system-suspend-symbolic"; title: "Sleep"; inactiveColor: root.cTile; inactiveHoverColor: root.cTileHover; borderColor: root.cTileBorder; textColor: root.cText; subtextColor: root.cSubtext; onClicked: { root.closePopup(); session.suspend() } }
                        QuickTile { Layout.fillWidth: true; Layout.preferredWidth: 1; iconName: "system-reboot-symbolic"; title: "Restart"; inactiveColor: root.cTile; inactiveHoverColor: root.cTileHover; borderColor: root.cTileBorder; textColor: root.cText; subtextColor: root.cSubtext; onClicked: { root.closePopup(); exec.run("$HOME/.local/bin/di-power-action reboot") } }
                        QuickTile { Layout.fillWidth: true; Layout.preferredWidth: 1; iconName: "system-shutdown-symbolic"; title: "Shut Down"; active: true; activeColor: root.cAccent; activeHoverColor: root.cAccentHover; fgOnActive: root.cOnAccent; textColor: root.cText; subtextColor: root.cSubtext; onClicked: { root.closePopup(); exec.run("$HOME/.local/bin/di-power-action shutdown") } }
                    }

                    QuickTile {
                        Layout.fillWidth: true; implicitHeight: 44; iconName: "system-log-out-symbolic"; title: "Log Out"
                        inactiveColor: root.cTile; inactiveHoverColor: root.cTileHover; borderColor: root.cTileBorder; textColor: root.cText; subtextColor: root.cSubtext
                        onClicked: { root.closePopup(); exec.run("$HOME/.local/bin/di-power-action logout") }
                    }
                }

                // ===== 2G. INLINE COUNTDOWN TIMER VIEW =====
                ColumnLayout {
                    visible: root.currentView === "timer"
                    Layout.fillWidth: true
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        HeaderCircleBtn { iconName: "go-previous-symbolic"; onBtnClicked: root.openView("modes") }
                        Text { text: "Timer"; color: root.cText; font.family: root.fontFam; font.pixelSize: 14; font.weight: Font.Bold }
                    }

                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 90; radius: 22
                        color: root.cTile; border.width: 1; border.color: root.timerRunning ? root.cAccent : root.cTileBorder
                        Text {
                            anchors.centerIn: parent
                            text: root.formatCountdown(root.timerRemaining > 0 ? root.timerRemaining : root.timerPreset)
                            color: root.timerRunning ? root.cAccent : root.cText
                            font.family: root.fontFam; font.pixelSize: 42; font.weight: Font.Light; font.features: ({ "tnum": 1 })
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Repeater {
                            model: [{ label: "5 min", sec: 300 }, { label: "15 min", sec: 900 }, { label: "25 min", sec: 1500 }]
                            Rectangle {
                                required property var modelData
                                readonly property bool selected: root.timerPreset === modelData.sec && root.timerRemaining === 0
                                Layout.fillWidth: true; Layout.preferredHeight: 36; radius: 18
                                color: selected ? root.cAccent : (preMa.containsMouse ? root.cTileHover : root.cTile)
                                border.width: 1; border.color: selected ? "transparent" : root.cTileBorder
                                Text { anchors.centerIn: parent; text: modelData.label; color: selected ? root.cOnAccent : root.cText; font.pixelSize: 12; font.weight: Font.DemiBold }
                                MouseArea { id: preMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.timerRunning = false; root.timerPreset = modelData.sec; root.timerRemaining = 0 } }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 40; radius: 20
                            color: startMa.containsMouse ? root.cAccentHover : root.cAccent
                            Text { anchors.centerIn: parent; text: root.timerRunning ? "Pause" : (root.timerRemaining > 0 ? "Resume" : "Start"); color: root.cOnAccent; font.pixelSize: 13; font.weight: Font.Bold }
                            MouseArea { id: startMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (!root.timerRunning) { if (root.timerRemaining <= 0) root.timerRemaining = root.timerPreset; root.timerRunning = true } else { root.timerRunning = false } } }
                        }
                        Rectangle {
                            Layout.preferredWidth: 84; Layout.preferredHeight: 40; radius: 20
                            color: rstMa.containsMouse ? root.cTileHover : root.cTile; border.width: 1; border.color: root.cTileBorder
                            Text { anchors.centerIn: parent; text: "Reset"; color: root.cText; font.pixelSize: 12; font.weight: Font.DemiBold }
                            MouseArea { id: rstMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.timerRunning = false; root.timerRemaining = 0 } }
                        }
                        }
                    }
                }
            }
        }
    }
    }

    readonly property var brightnessObj: brightness

    Timer {
        id: volDragReset
        interval: 600
        repeat: false
        onTriggered: root.volumeDragging = false
    }
}
