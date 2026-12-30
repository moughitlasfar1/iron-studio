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
import org.kde.kdeconnect as KDEConnect
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // === Material 3 Expressive / Obsidian Palette (Zero Blur) ===
    readonly property string fontFam: Plasmoid.configuration.fontFamily || Qt.application.font.family
    readonly property int cardRadius: Plasmoid.configuration.cornerRadius || 24
    readonly property int cardRimWidth: Plasmoid.configuration.rimWidth || 1
    readonly property bool useAccentIcon: Plasmoid.configuration.accentIcon === true
    readonly property color cBg: Qt.alpha(Plasmoid.configuration.surfaceColor || "#0b0d12", Plasmoid.configuration.surfaceAlpha || 0.97)
    readonly property color cTile: Qt.lighter(Plasmoid.configuration.surfaceColor || "#0b0d12", 1.55)
    readonly property color cTileHover: Qt.lighter(Plasmoid.configuration.surfaceColor || "#0b0d12", 1.95)
    readonly property color cAccent: Plasmoid.configuration.accentColor || Kirigami.Theme.highlightColor
    readonly property color cAccentHover: Qt.lighter(cAccent, 1.08)
    readonly property color cOnAccent: "#0b0d12"
    readonly property color cText: "#cdd6f4"
    readonly property color cSubtext: "#9aa3bd"
    readonly property color cBorder: Qt.alpha(Plasmoid.configuration.rimColor || "#cdd6f4", Plasmoid.configuration.rimAlpha || 0.12)
    readonly property color cTileBorder: Qt.rgba(205 / 255, 214 / 255, 244 / 255, 0.08)
    readonly property color cDanger: "#f38ba8"

    Plasmoid.icon: Plasmoid.configuration.panelIcon || "configure"
    toolTipMainText: "Control Center"
    toolTipSubText: notifs.count > 0 ? notifs.count + " notification" + (notifs.count === 1 ? "" : "s") : "Quick Settings"

    // === View Routing ===
    // "main" | "wifi" | "bluetooth" | "notifications" | "power"
    property string currentView: "main"
    property int notifTab: 0 // 0 = Notifications, 1 = Clipboard

    readonly property string cfgActiveView: Plasmoid.configuration.activeView || ""
    onCfgActiveViewChanged: {
        if (cfgActiveView === "main" || cfgActiveView === "wifi" || cfgActiveView === "bluetooth"
            || cfgActiveView === "timer" || cfgActiveView === "notifications" || cfgActiveView === "power") {
            openView(cfgActiveView)
        }
    }

    function openView(v) {
        currentView = v
        if (v === "wifi") {
            scanWifi()
        } else if (v === "bluetooth") {
            btTick++
        }
    }

    // === Live Date String (forced clean English LTR) ===
    property string headerDate: formatHeaderDate()
    function formatHeaderDate() {
        const d = new Date()
        const days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return days[d.getDay()] + ", " + d.getDate() + " " + months[d.getMonth()]
    }

    // === State Properties ===
    property real volume: 0
    property bool muted: false
    property bool volumeDragging: false
    property string profile: "balanced"
    property bool nightLight: false

    property bool wifiEnabled: true
    property string wifiSsid: ""
    property string activeVpn: ""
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
        if (btConnectedDevices.length > 0) {
            const dev = btConnectedDevices[0]
            if (dev.battery && dev.battery.percentage >= 0) {
                return dev.name + " · " + dev.battery.percentage + "%"
            }
            return dev.name
        }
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

    // === Countdown Timer & Layout Mode ===
    property int timerRemaining: 0
    property bool timerRunning: false
    property int timerPreset: 1500
    property string layoutMode: "standard"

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

    // === Shell Commands (only executed when expanded or on user click) ===
    readonly property string cmdGetVolume: "wpctl get-volume @DEFAULT_AUDIO_SINK@"
    readonly property string cmdGetProfile: "powerprofilesctl get"
    readonly property string cmdGetNight: "qdbus6 org.kde.KWin /org/kde/KWin/NightLight org.freedesktop.DBus.Properties.Get org.kde.KWin.NightLight enabled"
    readonly property string cmdGetWifiRadio: "nmcli radio wifi"
    readonly property string cmdGetActiveConns: "nmcli -t -f NAME,TYPE connection show --active"
    readonly property string cmdScanWifi: "nmcli -t -f ACTIVE,SSID,SIGNAL,SECURITY dev wifi list"
    readonly property string cmdGetIronMode: "cat \"$HOME/.config/iron-studio/active-mode\" \"$HOME/.config/iron-mode.state\" 2>/dev/null | head -n 1 || echo standard"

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
            } else if (source === root.cmdGetProfile) {
                if (out) root.profile = out
            } else if (source === root.cmdGetNight) {
                root.nightLight = (out === "true")
            } else if (source === root.cmdGetIronMode) {
                if (out) root.layoutMode = root.normalizeMode(out)
            } else if (source === root.cmdGetWifiRadio) {
                root.wifiEnabled = (out === "enabled")
                if (!root.wifiEnabled) root.wifiSsid = ""
            } else if (source === root.cmdGetActiveConns) {
                let ssid = ""
                let vpn = ""
                const lines = out ? out.split("\n") : []
                for (let i = 0; i < lines.length; i++) {
                    const idx = lines[i].lastIndexOf(":")
                    if (idx < 0) continue
                    const name = lines[i].slice(0, idx)
                    const type = lines[i].slice(idx + 1)
                    if (type === "802-11-wireless" && !ssid) ssid = name
                    if ((type === "vpn" || type === "wireguard") && !vpn) vpn = name
                }
                root.wifiSsid = ssid
                root.activeVpn = vpn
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
            } else if (source.indexOf("powerprofilesctl set ") === 0) {
                exec.run(root.cmdGetProfile)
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
            // Split on unescaped colons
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
        headerDate = formatHeaderDate()
        exec.run(cmdGetVolume)
        exec.run(cmdGetProfile)
        exec.run(cmdGetNight)
        exec.run(cmdGetWifiRadio)
        exec.run(cmdGetActiveConns)
        exec.run(cmdGetIronMode)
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

    function cycleProfile() {
        const order = ["power-saver", "balanced", "performance"]
        const idx = order.indexOf(profile)
        const next = order[(idx + 1) % order.length]
        profile = next
        exec.run("powerprofilesctl set " + next)
    }

    function profileLabel(p) {
        if (p === "performance") return "Performance"
        if (p === "power-saver") return "Power Saver"
        return "Balanced"
    }

    function profileIcon(p) {
        if (p === "performance") return "power-profile-performance-symbolic"
        if (p === "power-saver") return "power-profile-power-saver-symbolic"
        return "power-profile-balanced-symbolic"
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

    // === ZERO Background Polling When Popup Is Closed ===
    onExpandedChanged: {
        if (root.expanded) {
            if (cfgActiveView && cfgActiveView !== "") {
                openView(cfgActiveView)
            } else {
                currentView = "main"
            }
            refreshMain()
        } else {
            currentView = "main"
            volumeDragging = false
        }
    }

    Timer {
        id: refreshTimer
        interval: 3000
        repeat: true
        running: root.expanded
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

    KDEConnect.DevicesModel {
        id: phones
        displayFilter: KDEConnect.DevicesModel.Paired | KDEConnect.DevicesModel.Reachable
    }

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
        running: root.expanded && root.hasMedia && root.isPlaying && root.currentView === "main"
        triggeredOnStart: true
        onTriggered: {
            if (root.player) {
                root.player.updatePosition()
                root.mediaPos = root.player.position || 0
            }
        }
    }
    onPlayerChanged: mediaPos = player ? (player.position || 0) : 0

    // === Compact Panel Icon ===
    compactRepresentation: Item {
        Layout.preferredWidth: 26
        Layout.preferredHeight: 26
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
            onClicked: root.expanded = !root.expanded
        }
    }

    // === Full Popup Representation (Android 18 / Material 3 Expressive) ===
    fullRepresentation: Item {
        id: fullRoot
        readonly property int targetHeight: Math.min(720, Math.max(260, mainCol.implicitHeight + 32))
        Layout.preferredWidth: 384
        Layout.minimumWidth: 360
        Layout.maximumWidth: 400
        Layout.minimumHeight: 260
        Layout.preferredHeight: targetHeight
        Layout.maximumHeight: 720

        implicitWidth: 384
        implicitHeight: targetHeight

        Rectangle {
            id: popupFrame
            anchors.fill: parent
            radius: root.cardRadius
            color: root.cBg
            border.width: root.cardRimWidth
            border.color: root.cBorder
            clip: true

            ColumnLayout {
                id: mainCol
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 16
                spacing: 12

                // ===== 1. Compact Android-Style Header =====
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    spacing: 8

                    Text {
                        text: root.headerDate
                        color: root.cText
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Item { Layout.fillWidth: true }

                    // Compact Iron Studio shortcut moved to header (prevents footer overlap)
                    Rectangle {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        radius: 12
                        color: hdrStudioMa.containsMouse ? root.cTileHover : root.cTile
                        border.width: 1
                        border.color: root.cTileBorder
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: "preferences-desktop-theme-symbolic"
                            width: 13
                            height: 13
                            isMask: true
                            color: root.cAccent
                        }
                        MouseArea {
                            id: hdrStudioMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                exec.run("systemd-run --user --scope \"$HOME/.local/bin/iron-studio\"")
                                root.expanded = false
                            }
                        }
                        PC3.ToolTip { text: "Open Iron Studio"; visible: hdrStudioMa.containsMouse; delay: 250 }
                    }

                    Kirigami.Icon {
                        source: root.wifiEnabled
                            ? (root.wifiSsid.length > 0 ? "network-wireless-signal-excellent-symbolic" : "network-wireless-disconnected-symbolic")
                            : "network-wireless-off-symbolic"
                        Layout.preferredWidth: 14
                        Layout.preferredHeight: 14
                        isMask: true
                        color: root.wifiEnabled ? root.cText : root.cSubtext
                        opacity: root.wifiEnabled ? 0.85 : 0.45
                    }

                    Kirigami.Icon {
                        source: root.btEnabled ? "network-bluetooth-symbolic" : "network-bluetooth-inactive-symbolic"
                        Layout.preferredWidth: 14
                        Layout.preferredHeight: 14
                        isMask: true
                        color: root.btEnabled ? root.cText : root.cSubtext
                        opacity: root.btEnabled ? 0.85 : 0.45
                    }

                    Rectangle {
                        visible: battery.hasBatteries
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: battRow.implicitWidth + 14
                        radius: 11
                        color: root.cTile
                        border.width: 1
                        border.color: root.cTileBorder

                        RowLayout {
                            id: battRow
                            anchors.centerIn: parent
                            spacing: 4

                            Kirigami.Icon {
                                source: "battery-" + String(Math.round(battery.percent / 10) * 10).padStart(3, "0")
                                    + (battery.pluggedIn ? "-charging" : "") + "-symbolic"
                                Layout.preferredWidth: 13
                                Layout.preferredHeight: 13
                                isMask: true
                                color: battery.percent <= 20 && !battery.pluggedIn ? root.cDanger : root.cAccent
                            }

                            Text {
                                text: battery.percent + "%"
                                color: root.cText
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                }

                // ===== 2A. MAIN QUICK SETTINGS VIEW =====
                ColumnLayout {
                    visible: root.currentView === "main"
                    Layout.fillWidth: true
                    spacing: 12

                    // Sliders (Brightness + Volume)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 9

                        // Repeater bound directly to Brightness displays model roles
                        Repeater {
                            model: brightness.displays
                            PillSlider {
                                required property string displayName
                                required property int brightness
                                required property int maxBrightness
                                Layout.fillWidth: true
                                iconName: "brightness-high-symbolic"
                                trackColor: root.cTile
                                fillColor: root.cAccent
                                fgOnFill: root.cOnAccent
                                textColor: root.cText
                                from: Math.max(1, Math.round(maxBrightness * 0.02))
                                to: Math.max(1, maxBrightness)
                                value: brightness
                                onMoved: function (newVal) {
                                    root.brightnessObj.setBrightness(displayName, Math.round(newVal))
                                }
                            }
                        }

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
                    }

                    // Row 1: Split-Tap Connection Pills (Wi-Fi + Bluetooth)
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 10
                        rowSpacing: 10

                        SplitTile {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            iconName: root.wifiEnabled
                                ? "network-wireless-signal-excellent-symbolic"
                                : "network-wireless-off-symbolic"
                            title: "Wi-Fi"
                            subtitle: !root.wifiEnabled ? "Off" : (root.wifiSsid.length > 0 ? root.wifiSsid : "On")
                            active: root.wifiEnabled
                            activeColor: root.cAccent
                            activeHoverColor: root.cAccentHover
                            inactiveColor: root.cTile
                            inactiveHoverColor: root.cTileHover
                            fgOnActive: root.cOnAccent
                            textColor: root.cText
                            subtextColor: root.cSubtext
                            onToggleClicked: root.toggleWifi()
                            onExpandClicked: root.openView("wifi")
                        }

                        SplitTile {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            iconName: root.btEnabled
                                ? "network-bluetooth-symbolic"
                                : "network-bluetooth-inactive-symbolic"
                            title: "Bluetooth"
                            subtitle: root.btSubtitle
                            active: root.btEnabled
                            activeColor: root.cAccent
                            activeHoverColor: root.cAccentHover
                            inactiveColor: root.cTile
                            inactiveHoverColor: root.cTileHover
                            fgOnActive: root.cOnAccent
                            textColor: root.cText
                            subtextColor: root.cSubtext
                            onToggleClicked: root.toggleBluetooth()
                            onExpandClicked: root.openView("bluetooth")
                        }
                    }

                    // Row 2: 2x2 Compact Quick Toggle Grid
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 10
                        rowSpacing: 10

                        QuickTile {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            iconName: "weather-clear-night-symbolic"
                            title: "Night Light"
                            subtitle: root.nightLight ? "Warm" : "Off"
                            active: root.nightLight
                            activeColor: root.cAccent
                            activeHoverColor: root.cAccentHover
                            inactiveColor: root.cTile
                            inactiveHoverColor: root.cTileHover
                            fgOnActive: root.cOnAccent
                            textColor: root.cText
                            subtextColor: root.cSubtext
                            onClicked: root.toggleNightLight()
                        }

                        QuickTile {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            iconName: root.dnd ? "notification-disabled-symbolic" : "notification-active-symbolic"
                            title: "Do Not Disturb"
                            subtitle: root.dnd ? "Quiet" : "Off"
                            active: root.dnd
                            activeColor: root.cAccent
                            activeHoverColor: root.cAccentHover
                            inactiveColor: root.cTile
                            inactiveHoverColor: root.cTileHover
                            fgOnActive: root.cOnAccent
                            textColor: root.cText
                            subtextColor: root.cSubtext
                            onClicked: root.toggleDnd()
                        }

                        // KDE Connect tile (dynamic reachable phone or fallback)
                        QuickTile {
                            visible: phones.count === 0
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            iconName: "kdeconnect-symbolic"
                            title: "KDE Connect"
                            subtitle: "No device"
                            active: false
                            activeColor: root.cAccent
                            activeHoverColor: root.cAccentHover
                            inactiveColor: root.cTile
                            inactiveHoverColor: root.cTileHover
                            fgOnActive: root.cOnAccent
                            textColor: root.cText
                            subtextColor: root.cSubtext
                            onClicked: {
                                exec.run("kdeconnect-app")
                                root.expanded = false
                            }
                        }

                        Repeater {
                            model: phones.count > 0 ? 1 : 0
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 54
                                Repeater {
                                    model: phones
                                    QuickTile {
                                        id: phoneTile
                                        required property int index
                                        required property string deviceId
                                        required property string name
                                        visible: index === 0
                                        anchors.fill: parent
                                        readonly property var dev: KDEConnect.DeviceDbusInterfaceFactory.create(deviceId)
                                        readonly property var bat: batChk.available ? KDEConnect.DeviceBatteryDbusInterfaceFactory.create(deviceId) : null
                                        KDEConnect.PluginChecker { id: batChk; pluginName: "battery"; device: phoneTile.dev }
                                        KDEConnect.PluginChecker { id: ringChk; pluginName: "findmyphone"; device: phoneTile.dev }
                                        iconName: "smartphone-symbolic"
                                        title: name
                                        subtitle: bat && bat.charge > -1
                                            ? bat.charge + "%" + (bat.isCharging ? " · Charging" : "")
                                            : "Connected"
                                        active: true
                                        activeColor: root.cAccent
                                        activeHoverColor: root.cAccentHover
                                        inactiveColor: root.cTile
                                        inactiveHoverColor: root.cTileHover
                                        fgOnActive: root.cOnAccent
                                        textColor: root.cText
                                        subtextColor: root.cSubtext
                                        actionIcon: ringChk.available ? "audio-volume-high-symbolic" : ""
                                        onClicked: {
                                            exec.run("kdeconnect-app")
                                            root.expanded = false
                                        }
                                        onActionClicked: KDEConnect.FindMyPhoneDbusInterfaceFactory.create(phoneTile.deviceId).ring()
                                    }
                                }
                            }
                        }

                        QuickTile {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            iconName: root.profileIcon(root.profile)
                            title: "Power Mode"
                            subtitle: root.profileLabel(root.profile)
                            active: root.profile === "performance"
                            activeColor: root.cAccent
                            activeHoverColor: root.cAccentHover
                            inactiveColor: root.cTile
                            inactiveHoverColor: root.cTileHover
                            fgOnActive: root.cOnAccent
                            textColor: root.cText
                            subtextColor: root.cSubtext
                            onClicked: root.cycleProfile()
                        }
                    }

                    // Row 2B: Bento Quick Actions (Capture · Timer · Lock)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 40
                            radius: 16
                            color: capMa.containsMouse ? root.cTileHover : root.cTile
                            border.width: 1
                            border.color: root.cTileBorder
                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6
                                Kirigami.Icon {
                                    source: "camera-photo-symbolic"
                                    Layout.preferredWidth: 15
                                    Layout.preferredHeight: 15
                                    isMask: true
                                    color: root.cText
                                }
                                Text {
                                    text: "Capture"
                                    color: root.cText
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }
                            }
                            MouseArea {
                                id: capMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.expanded = false
                                    exec.run("sh -c 'sleep 0.3 && spectacle -r &' ")
                                }
                            }
                        }

                        Rectangle {
                            readonly property bool tActive: root.timerRunning || root.timerRemaining > 0
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 40
                            radius: 16
                            color: tActive
                                ? (tmrMa.containsMouse ? root.cAccentHover : root.cAccent)
                                : (tmrMa.containsMouse ? root.cTileHover : root.cTile)
                            border.width: 1
                            border.color: tActive ? "transparent" : root.cTileBorder
                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6
                                Kirigami.Icon {
                                    source: "chronometer-symbolic"
                                    Layout.preferredWidth: 15
                                    Layout.preferredHeight: 15
                                    isMask: true
                                    color: parent.parent.tActive ? root.cOnAccent : root.cText
                                }
                                Text {
                                    text: parent.parent.tActive ? root.formatCountdown(root.timerRemaining) : "Timer"
                                    color: parent.parent.tActive ? root.cOnAccent : root.cText
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                            MouseArea {
                                id: tmrMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openView("timer")
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 40
                            radius: 16
                            color: lckMa.containsMouse ? root.cTileHover : root.cTile
                            border.width: 1
                            border.color: root.cTileBorder
                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6
                                Kirigami.Icon {
                                    source: "system-lock-screen-symbolic"
                                    Layout.preferredWidth: 15
                                    Layout.preferredHeight: 15
                                    isMask: true
                                    color: root.cText
                                }
                                Text {
                                    text: "Lock"
                                    color: root.cText
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }
                            }
                            MouseArea {
                                id: lckMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.expanded = false
                                    session.lock()
                                }
                            }
                        }
                    }

                    // Compact Android 18 Media Player Card (auto-hides when nothing playing)
                    Rectangle {
                        visible: root.hasMedia
                        Layout.fillWidth: true
                        implicitHeight: mediaCol.implicitHeight + 20
                        radius: 20
                        color: root.cTile
                        border.width: 1
                        border.color: root.cTileBorder

                        ColumnLayout {
                            id: mediaCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 11
                            spacing: 9

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 44
                                    Layout.preferredHeight: 44
                                    radius: 12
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
                                        width: 22
                                        height: 22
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
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.player ? (root.player.artist || root.player.identity || "") : ""
                                        color: root.cSubtext
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                }

                                RowLayout {
                                    spacing: 4

                                    Rectangle {
                                        Layout.preferredWidth: 28
                                        Layout.preferredHeight: 28
                                        radius: 14
                                        color: prevMa.containsMouse ? root.cTileHover : "transparent"
                                        Kirigami.Icon {
                                            anchors.centerIn: parent
                                            source: "media-skip-backward-symbolic"
                                            width: 15; height: 15
                                            isMask: true; color: root.cText
                                        }
                                        MouseArea {
                                            id: prevMa; anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.player) root.player.Previous()
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 34
                                        Layout.preferredHeight: 34
                                        radius: 17
                                        color: ppMa.containsMouse ? root.cAccentHover : root.cAccent
                                        Kirigami.Icon {
                                            anchors.centerIn: parent
                                            source: root.isPlaying ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                                            width: 16; height: 16
                                            isMask: true; color: root.cOnAccent
                                        }
                                        MouseArea {
                                            id: ppMa; anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.player) root.player.PlayPause()
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 28
                                        Layout.preferredHeight: 28
                                        radius: 14
                                        color: nextMa.containsMouse ? root.cTileHover : "transparent"
                                        Kirigami.Icon {
                                            anchors.centerIn: parent
                                            source: "media-skip-forward-symbolic"
                                            width: 15; height: 15
                                            isMask: true; color: root.cText
                                        }
                                        MouseArea {
                                            id: nextMa; anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.player) root.player.Next()
                                        }
                                    }
                                }
                            }

                            // Sleek seek bar
                            Item {
                                visible: !!root.player && (root.player.length || 0) > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: 10

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: 4
                                    radius: 2
                                    color: Qt.rgba(205 / 255, 214 / 255, 244 / 255, 0.14)

                                    Rectangle {
                                        height: parent.height
                                        radius: 2
                                        color: root.cAccent
                                        width: {
                                            const len = root.player ? (root.player.length || 1) : 1
                                            const f = Math.max(0, Math.min(1, root.mediaPos / len))
                                            return parent.width * f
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

                    // Compact 1-Click Layout Mode Switcher (Standard · Zen · Creator — spacious, zero truncation)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        radius: 18
                        color: root.cTile
                        border.width: 1
                        border.color: root.cTileBorder

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 4
                            spacing: 4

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
                                    Layout.preferredWidth: 1
                                    Layout.fillHeight: true
                                    radius: 14
                                    color: selected
                                        ? root.cAccent
                                        : (modeMa.containsMouse ? root.cTileHover : "transparent")

                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        color: selected ? root.cOnAccent : root.cSubtext
                                        font.pixelSize: 12
                                        font.weight: selected ? Font.Bold : Font.Medium
                                        elide: Text.ElideNone
                                    }

                                    MouseArea {
                                        id: modeMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.layoutMode = modelData.id
                                            exec.run("systemd-run --user --scope \"$HOME/.local/bin/iron-mode\" " + modelData.id)
                                            root.expanded = false
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ===== 2B. INLINE WI-FI NETWORKS VIEW =====
                ColumnLayout {
                    visible: root.currentView === "wifi"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                            color: wBackMa.containsMouse ? root.cTileHover : root.cTile
                            Kirigami.Icon {
                                anchors.centerIn: parent; source: "go-previous-symbolic"
                                width: 16; height: 16; isMask: true; color: root.cText
                            }
                            MouseArea { id: wBackMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openView("main") }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Wi-Fi Networks"
                            color: root.cText; font.pixelSize: 14; font.weight: Font.Bold
                        }

                        Rectangle {
                            Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                            color: wRefMa.containsMouse ? root.cTileHover : root.cTile
                            Kirigami.Icon {
                                anchors.centerIn: parent; source: "view-refresh-symbolic"
                                width: 15; height: 15; isMask: true; color: root.cText
                            }
                            MouseArea { id: wRefMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.scanWifi() }
                        }

                        Rectangle {
                            Layout.preferredWidth: 46; Layout.preferredHeight: 26; radius: 13
                            color: root.wifiEnabled ? root.cAccent : root.cTile
                            border.width: 1
                            border.color: root.wifiEnabled ? "transparent" : root.cTileBorder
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

                    Text {
                        visible: root.wifiError.length > 0
                        text: root.wifiError
                        color: root.cDanger
                        font.pixelSize: 11
                    }

                    Rectangle {
                        visible: !root.wifiEnabled || root.wifiList.length === 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: 84
                        radius: 16
                        color: root.cTile
                        Text {
                            anchors.centerIn: parent
                            text: !root.wifiEnabled ? "Wi-Fi is turned off"
                                : (root.wifiScanning ? "Scanning for networks…" : "No networks found")
                            color: root.cSubtext
                            font.pixelSize: 12
                        }
                    }

                    ListView {
                        visible: root.wifiEnabled && root.wifiList.length > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(260, Math.max(120, root.wifiList.length * 52))
                        Layout.maximumHeight: 260
                        model: root.wifiList
                        spacing: 6
                        clip: true

                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width
                            height: 46
                            radius: 14
                            color: modelData.active
                                ? (wfMa.containsMouse ? root.cAccentHover : root.cAccent)
                                : (wfMa.containsMouse ? root.cTileHover : root.cTile)
                            border.width: 1
                            border.color: modelData.active ? "transparent" : root.cTileBorder

                            readonly property color fg: modelData.active ? root.cOnAccent : root.cText
                            readonly property color fgSub: modelData.active ? Qt.rgba(11/255,13/255,18/255,0.75) : root.cSubtext

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Kirigami.Icon {
                                    source: root.wifiSignalIcon(modelData.signal)
                                    Layout.preferredWidth: 18; Layout.preferredHeight: 18
                                    isMask: true; color: fg
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.ssid
                                    color: fg
                                    font.pixelSize: 13
                                    font.weight: modelData.active ? Font.Bold : Font.Medium
                                    elide: Text.ElideRight
                                }

                                Kirigami.Icon {
                                    visible: modelData.secured
                                    source: "lock-symbolic"
                                    Layout.preferredWidth: 13; Layout.preferredHeight: 13
                                    isMask: true; color: fgSub
                                }

                                Text {
                                    text: modelData.active ? "Connected" : modelData.signal + "%"
                                    color: fgSub
                                    font.pixelSize: 11
                                    font.weight: modelData.active ? Font.DemiBold : Font.Normal
                                    font.features: ({ "tnum": 1 })
                                }
                            }

                            MouseArea {
                                id: wfMa; anchors.fill: parent; hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (!modelData.active) root.connectWifi(modelData.ssid)
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: 14
                        color: wfSetMa.containsMouse ? root.cTileHover : root.cTile
                        border.width: 1; border.color: root.cTileBorder
                        RowLayout {
                            anchors.centerIn: parent; spacing: 6
                            Kirigami.Icon { source: "preferences-system-symbolic"; width: 14; height: 14; isMask: true; color: root.cText }
                            Text { text: "Network Settings"; color: root.cText; font.pixelSize: 12; font.weight: Font.Medium }
                        }
                        MouseArea {
                            id: wfSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { exec.run("kcmshell6 kcm_networkmanagement"); root.expanded = false }
                        }
                    }
                }

                // ===== 2C. INLINE BLUETOOTH DEVICES VIEW =====
                ColumnLayout {
                    visible: root.currentView === "bluetooth"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                            color: bBackMa.containsMouse ? root.cTileHover : root.cTile
                            Kirigami.Icon {
                                anchors.centerIn: parent; source: "go-previous-symbolic"
                                width: 16; height: 16; isMask: true; color: root.cText
                            }
                            MouseArea { id: bBackMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openView("main") }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Bluetooth Devices"
                            color: root.cText; font.pixelSize: 14; font.weight: Font.Bold
                        }

                        Rectangle {
                            Layout.preferredWidth: 46; Layout.preferredHeight: 26; radius: 13
                            color: root.btEnabled ? root.cAccent : root.cTile
                            border.width: 1
                            border.color: root.btEnabled ? "transparent" : root.cTileBorder
                            Rectangle {
                                width: 18; height: 18; radius: 9
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.btEnabled ? parent.width - width - 4 : 4
                                color: root.btEnabled ? root.cOnAccent : root.cSubtext
                                Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleBluetooth() }
                        }
                    }

                    Rectangle {
                        visible: !root.btEnabled || root.btPairedDevices.length === 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: 84
                        radius: 16
                        color: root.cTile
                        Text {
                            anchors.centerIn: parent
                            text: !root.btEnabled ? "Bluetooth is turned off" : "No paired devices"
                            color: root.cSubtext
                            font.pixelSize: 12
                        }
                    }

                    ListView {
                        visible: root.btEnabled && root.btPairedDevices.length > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(260, Math.max(120, root.btPairedDevices.length * 54))
                        Layout.maximumHeight: 260
                        model: root.btPairedDevices
                        spacing: 6
                        clip: true

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isConnected: !!(modelData && modelData.connected)
                            width: ListView.view.width
                            height: 48
                            radius: 14
                            color: isConnected
                                ? (btMa.containsMouse ? root.cAccentHover : root.cAccent)
                                : (btMa.containsMouse ? root.cTileHover : root.cTile)
                            border.width: 1
                            border.color: isConnected ? "transparent" : root.cTileBorder

                            readonly property color fg: isConnected ? root.cOnAccent : root.cText
                            readonly property color fgSub: isConnected ? Qt.rgba(11/255,13/255,18/255,0.75) : root.cSubtext

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Kirigami.Icon {
                                    source: (modelData && modelData.icon) ? modelData.icon : "network-bluetooth-symbolic"
                                    Layout.preferredWidth: 20; Layout.preferredHeight: 20
                                    isMask: true; color: fg
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData ? (modelData.name || modelData.address || "Bluetooth Device") : ""
                                        color: fg
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            if (modelData && modelData.connected) {
                                                if (modelData.battery && modelData.battery.percentage >= 0) {
                                                    return "Connected · " + modelData.battery.percentage + "%"
                                                }
                                                return "Connected · Tap to disconnect"
                                            }
                                            return "Paired · Tap to connect"
                                        }
                                        color: fgSub
                                        font.pixelSize: 11
                                    }
                                }
                            }

                            MouseArea {
                                id: btMa; anchors.fill: parent; hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!modelData) return
                                    if (modelData.connected) modelData.disconnectFromDevice()
                                    else modelData.connectToDevice()
                                    delayedBtRefresh.restart()
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: 14
                        color: btSetMa.containsMouse ? root.cTileHover : root.cTile
                        border.width: 1; border.color: root.cTileBorder
                        RowLayout {
                            anchors.centerIn: parent; spacing: 6
                            Kirigami.Icon { source: "list-add-symbolic"; width: 14; height: 14; isMask: true; color: root.cText }
                            Text { text: "Pair New / Bluetooth Settings"; color: root.cText; font.pixelSize: 12; font.weight: Font.Medium }
                        }
                        MouseArea {
                            id: btSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { exec.run("kcmshell6 kcm_bluetooth"); root.expanded = false }
                        }
                    }
                }

                // ===== 2D. INLINE NOTIFICATIONS + CLIPBOARD VIEW =====
                ColumnLayout {
                    visible: root.currentView === "notifications"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                            color: nBackMa.containsMouse ? root.cTileHover : root.cTile
                            Kirigami.Icon {
                                anchors.centerIn: parent; source: "go-previous-symbolic"
                                width: 16; height: 16; isMask: true; color: root.cText
                            }
                            MouseArea { id: nBackMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openView("main") }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 16
                            color: root.cTile
                            RowLayout {
                                anchors.fill: parent; anchors.margins: 3; spacing: 3
                                Rectangle {
                                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 13
                                    color: root.notifTab === 0 ? root.cAccent : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "Notifs" + (notifs.count > 0 ? " (" + notifs.count + ")" : "")
                                        font.pixelSize: 12; font.weight: Font.DemiBold
                                        color: root.notifTab === 0 ? root.cOnAccent : root.cSubtext
                                    }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.notifTab = 0 }
                                }
                                Rectangle {
                                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 13
                                    color: root.notifTab === 1 ? root.cAccent : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "Clipboard"
                                        font.pixelSize: 12; font.weight: Font.DemiBold
                                        color: root.notifTab === 1 ? root.cOnAccent : root.cSubtext
                                    }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.notifTab = 1 }
                                }
                            }
                        }

                        Rectangle {
                            visible: root.notifTab === 0 ? notifs.count > 0 : clipModel.count > 0
                            Layout.preferredHeight: 32; Layout.preferredWidth: 54; radius: 16
                            color: clrMa.containsMouse ? root.cTileHover : root.cTile
                            Text { anchors.centerIn: parent; text: "Clear"; color: root.cText; font.pixelSize: 11; font.weight: Font.DemiBold }
                            MouseArea {
                                id: clrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.notifTab === 0) {
                                        for (let i = notifs.count - 1; i >= 0; i--) notifs.close(notifs.index(i, 0))
                                    } else {
                                        clipModel.clearHistory()
                                    }
                                }
                            }
                        }
                    }

                    // Notifications list
                    Item {
                        visible: root.notifTab === 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: 260

                        Text {
                            anchors.centerIn: parent
                            visible: notifs.count === 0
                            text: root.dnd ? "Do Not Disturb is active" : "All caught up"
                            color: root.cSubtext
                            font.pixelSize: 13
                        }

                        ListView {
                            anchors.fill: parent
                            visible: notifs.count > 0
                            model: notifs
                            spacing: 6
                            clip: true
                            delegate: Rectangle {
                                required property int index
                                required property string summary
                                required property string body
                                required property string applicationName
                                width: ListView.view.width
                                implicitHeight: nCol.implicitHeight + 16
                                radius: 14
                                color: root.cTile
                                border.width: 1; border.color: root.cTileBorder
                                ColumnLayout {
                                    id: nCol
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    anchors.margins: 10; spacing: 2
                                    RowLayout {
                                        Text {
                                            Layout.fillWidth: true
                                            text: summary || applicationName
                                            color: root.cText; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideRight
                                        }
                                        Text {
                                            text: "✕"; color: root.cSubtext; font.pixelSize: 11
                                            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: notifs.close(notifs.index(index, 0)) }
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        visible: body.length > 0
                                        text: body; textFormat: Text.StyledText
                                        color: root.cSubtext; font.pixelSize: 11; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }

                    // Clipboard list
                    Item {
                        visible: root.notifTab === 1
                        Layout.fillWidth: true
                        Layout.preferredHeight: 260

                        Text {
                            anchors.centerIn: parent
                            visible: clipModel.count === 0
                            text: "Clipboard is empty"
                            color: root.cSubtext
                            font.pixelSize: 13
                        }

                        ListView {
                            anchors.fill: parent
                            visible: clipModel.count > 0
                            model: clipModel
                            spacing: 6
                            clip: true
                            delegate: Rectangle {
                                required property int index
                                required property string display
                                required property var uuid
                                width: ListView.view.width
                                height: 42
                                radius: 12
                                color: cMa.containsMouse ? root.cTileHover : root.cTile
                                border.width: 1; border.color: index === 0 ? root.cAccent : root.cTileBorder
                                Text {
                                    anchors.fill: parent; anchors.margins: 10
                                    verticalAlignment: Text.AlignVCenter
                                    text: display.trim().replace(/\s+/g, " ").slice(0, 120)
                                    color: root.cText; font.pixelSize: 12; elide: Text.ElideRight
                                }
                                MouseArea { id: cMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: clipModel.moveToTop(uuid) }
                            }
                        }
                    }
                }

                // ===== 2E. INLINE POWER MENU VIEW =====
                ColumnLayout {
                    visible: root.currentView === "power"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle {
                            Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                            color: pBackMa.containsMouse ? root.cTileHover : root.cTile
                            Kirigami.Icon { anchors.centerIn: parent; source: "go-previous-symbolic"; width: 16; height: 16; isMask: true; color: root.cText }
                            MouseArea { id: pBackMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openView("main") }
                        }
                        Text { text: "Power"; color: root.cText; font.pixelSize: 14; font.weight: Font.Bold }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2; columnSpacing: 10; rowSpacing: 10
                        QuickTile { Layout.fillWidth: true; Layout.preferredWidth: 1; iconName: "system-lock-screen-symbolic"; title: "Lock"; onClicked: { root.expanded = false; session.lock() } }
                        QuickTile { Layout.fillWidth: true; Layout.preferredWidth: 1; iconName: "system-suspend-symbolic"; title: "Sleep"; onClicked: { root.expanded = false; session.suspend() } }
                        QuickTile { Layout.fillWidth: true; Layout.preferredWidth: 1; iconName: "system-reboot-symbolic"; title: "Restart"; onClicked: { root.expanded = false; session.requestReboot() } }
                        QuickTile { Layout.fillWidth: true; Layout.preferredWidth: 1; iconName: "system-shutdown-symbolic"; title: "Shut Down"; active: true; onClicked: { root.expanded = false; session.requestShutdown() } }
                    }

                    QuickTile {
                        Layout.fillWidth: true
                        implicitHeight: 44
                        iconName: "system-log-out-symbolic"
                        title: "Log Out"
                        onClicked: { root.expanded = false; session.requestLogout() }
                    }
                }

                // ===== 2F. INLINE COUNTDOWN TIMER VIEW =====
                ColumnLayout {
                    visible: root.currentView === "timer"
                    Layout.fillWidth: true
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle {
                            Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                            color: tmBackMa.containsMouse ? root.cTileHover : root.cTile
                            Kirigami.Icon { anchors.centerIn: parent; source: "go-previous-symbolic"; width: 16; height: 16; isMask: true; color: root.cText }
                            MouseArea { id: tmBackMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openView("main") }
                        }
                        Text { text: "Timer"; color: root.cText; font.pixelSize: 14; font.weight: Font.Bold }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 92
                        radius: 20
                        color: root.cTile
                        border.width: 1
                        border.color: root.timerRunning ? Qt.rgba(148 / 255, 226 / 255, 213 / 255, 0.35) : root.cTileBorder
                        Text {
                            anchors.centerIn: parent
                            text: root.formatCountdown(root.timerRemaining > 0 ? root.timerRemaining : root.timerPreset)
                            color: root.timerRunning ? root.cAccent : root.cText
                            font.pixelSize: 42
                            font.weight: Font.Light
                            font.features: ({ "tnum": 1 })
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: [
                                { label: "5 min", sec: 300 },
                                { label: "15 min", sec: 900 },
                                { label: "25 min", sec: 1500 }
                            ]
                            Rectangle {
                                required property var modelData
                                readonly property bool selected: root.timerPreset === modelData.sec && root.timerRemaining === 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                radius: 14
                                color: selected ? root.cAccent : (preMa.containsMouse ? root.cTileHover : root.cTile)
                                border.width: 1
                                border.color: selected ? "transparent" : root.cTileBorder
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: selected ? root.cOnAccent : root.cText
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }
                                MouseArea {
                                    id: preMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.timerRunning = false
                                        root.timerPreset = modelData.sec
                                        root.timerRemaining = 0
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            radius: 16
                            color: startMa.containsMouse ? root.cAccentHover : root.cAccent
                            Text {
                                anchors.centerIn: parent
                                text: root.timerRunning ? "Pause" : (root.timerRemaining > 0 ? "Resume" : "Start")
                                color: root.cOnAccent
                                font.pixelSize: 13
                                font.weight: Font.Bold
                            }
                            MouseArea {
                                id: startMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!root.timerRunning) {
                                        if (root.timerRemaining <= 0) root.timerRemaining = root.timerPreset
                                        root.timerRunning = true
                                    } else {
                                        root.timerRunning = false
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 84
                            Layout.preferredHeight: 40
                            radius: 16
                            color: rstMa.containsMouse ? root.cTileHover : root.cTile
                            border.width: 1
                            border.color: root.cTileBorder
                            Text {
                                anchors.centerIn: parent
                                text: "Reset"
                                color: root.cText
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                id: rstMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.timerRunning = false
                                    root.timerRemaining = 0
                                }
                            }
                        }
                    }
                }

                // ===== 3. Compact Footer Row =====
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: root.currentView !== "main" ? "Quick Settings"
                            : (root.activeVpn.length > 0 ? "VPN · " + root.activeVpn
                            : (root.wifiSsid.length > 0 ? root.wifiSsid : "No connection"))
                        color: root.cSubtext
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }

                    // Notifications bell pill with unread badge
                    Rectangle {
                        Layout.preferredHeight: 34
                        Layout.preferredWidth: bellRow.implicitWidth + 18
                        radius: 17
                        color: root.currentView === "notifications" ? root.cAccent
                            : (bellMa.containsMouse ? root.cTileHover : root.cTile)
                        border.width: 1
                        border.color: root.currentView === "notifications" ? "transparent" : root.cTileBorder

                        RowLayout {
                            id: bellRow
                            anchors.centerIn: parent
                            spacing: 5
                            Kirigami.Icon {
                                source: "notification-active-symbolic"
                                opacity: root.dnd ? 0.55 : 1.0
                                Layout.preferredWidth: 16; Layout.preferredHeight: 16
                                isMask: true
                                color: root.currentView === "notifications" ? root.cOnAccent : root.cText
                            }
                            Text {
                                visible: notifs.count > 0
                                text: notifs.count > 99 ? "99+" : String(notifs.count)
                                color: root.currentView === "notifications" ? root.cOnAccent : root.cAccent
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                font.features: ({ "tnum": 1 })
                            }
                        }

                        MouseArea {
                            id: bellMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.openView(root.currentView === "notifications" ? "main" : "notifications")
                        }
                    }

                    // Settings gear circle
                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        radius: 17
                        color: setMa.containsMouse ? root.cTileHover : root.cTile
                        border.width: 1; border.color: root.cTileBorder
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: "preferences-system-symbolic"
                            width: 16; height: 16
                            isMask: true; color: root.cText
                        }
                        MouseArea {
                            id: setMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { exec.run("systemsettings"); root.expanded = false }
                        }
                    }

                    // Power accent circle
                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        radius: 17
                        color: root.currentView === "power" ? root.cAccentHover : root.cAccent
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: "system-shutdown-symbolic"
                            width: 16; height: 16
                            isMask: true; color: root.cOnAccent
                        }
                        MouseArea {
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.openView(root.currentView === "power" ? "main" : "power")
                        }
                    }
                }
            }
        }
    }

    // Expose brightness object cleanly for Repeater delegates
    readonly property var brightnessObj: brightness

    Timer {
        id: volDragReset
        interval: 600
        repeat: false
        onTriggered: root.volumeDragging = false
    }
}
