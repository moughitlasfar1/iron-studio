import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.kicker as Kicker
import org.kde.notificationmanager as NotificationManager
import org.kde.plasma.private.clipboard as Clip
import org.kde.kdeconnect as KDEConnect

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    activationTogglesExpanded: false
    preferredRepresentation: fullRepresentation
    compactRepresentation: null

    readonly property color accentColor: Plasmoid.configuration.accentColor || Kirigami.Theme.highlightColor
    readonly property color surfaceRaw: Plasmoid.configuration.surfaceColor || "#1E1E38"
    readonly property color elevatedRaw: Plasmoid.configuration.surfaceElevated || "#262646"
    readonly property bool isLightSurface: (0.299 * surfaceRaw.r + 0.587 * surfaceRaw.g + 0.114 * surfaceRaw.b) > 0.58
    readonly property color cardBg: Qt.alpha(elevatedRaw, 0.98)
    readonly property color cardBorder: Plasmoid.configuration.rimColor || "#383861"
    readonly property color iconBg: isLightSurface ? Qt.darker(surfaceRaw, 1.04) : Qt.lighter(surfaceRaw, 1.18)
    readonly property color pillBorder: Qt.alpha(cardBorder, 1.0)
    readonly property color dividerColor: Qt.alpha(cardBorder, 0.85)
    readonly property color textPrimary: Plasmoid.configuration.textColor || "#ECEBFF"
    readonly property color textSubtitle: Plasmoid.configuration.mutedColor || "#A8A4CC"
    readonly property color textMuted: Qt.alpha(textSubtitle, 0.92)
    readonly property color textDim: Qt.alpha(textSubtitle, 0.72)
    readonly property color hoverTint: isLightSurface ? Qt.darker(elevatedRaw, 1.08) : Qt.lighter(elevatedRaw, 1.24)

    readonly property string helperPath: Qt.resolvedUrl("../scripts/active-apps-helper.py").toString().replace(/^file:\/\//, "")

    property Item buttonItem: null
    property var sheetWin: null
    property double _lastToggleMs: 0

    // "main" | "notifications" | "clipboard" | "disks"
    property string currentView: "main"
    property var trayApps: []
    property var removableDrives: []
    property bool loadingApps: false

    // Weather cache (fetched on open at most every 15 min — zero background timer)
    property string weatherSubtitle: "Kenitra · Tap to refresh"
    property double weatherLastFetchMs: 0

    Plasmoid.status: (root.sheetWin && root.sheetWin.visible)
        ? PlasmaCore.Types.RequiresAttentionStatus
        : PlasmaCore.Types.PassiveStatus

    // Live Models (no background polling loops)
    NotificationManager.Notifications {
        id: notifModel
        showExpired: false
        showDismissed: false
        showJobs: false
        showNotifications: true
        groupMode: NotificationManager.Notifications.GroupDisabled
        sortMode: NotificationManager.Notifications.SortByDate
        sortOrder: Qt.DescendingOrder
    }

    Clip.HistoryModel {
        id: clipModel
    }

    KDEConnect.DevicesModel {
        id: kdecModel
        displayFilter: KDEConnect.DevicesModel.Paired
    }

    readonly property string kdeConnectSubtitle: {
        if (kdecModel.count === 0) {
            return "Ready";
        }
        return kdecModel.count === 1 ? "1 paired device" : (kdecModel.count + " paired devices");
    }

    readonly property string drivesSubtitle: {
        const d = root.removableDrives;
        if (!d || d.length === 0) {
            return "No removable drives";
        }
        if (d.length === 1) {
            const first = d[0];
            return first.label + (first.size ? " · " + first.size : "");
        }
        return d.length + " drives connected";
    }

    readonly property string clipSubtitle: {
        if (clipModel.count === 0) {
            return "Clipboard ready";
        }
        return clipModel.count === 1 ? "1 saved item" : (clipModel.count + " saved items");
    }

    P5Support.DataSource {
        id: execSrc
        engine: "executable"
        connectedSources: []
        onNewData: function(source, data) {
            const out = (data && data.stdout !== undefined) ? String(data.stdout).trim() : "";
            execSrc.disconnectSource(source);
            if (source.indexOf("--list") >= 0 || source.indexOf("--cached") >= 0) {
                if (source.indexOf("--list") >= 0) {
                    root.loadingApps = false;
                }
                if (out.length > 0) {
                    try {
                        const parsed = JSON.parse(out);
                        if (Array.isArray(parsed.apps)) {
                            root.trayApps = parsed.apps;
                        }
                        if (Array.isArray(parsed.drives)) {
                            root.removableDrives = parsed.drives;
                        }
                    } catch (e) {
                        // Keep last valid list
                    }
                }
            }
        }
    }

    Timer {
        id: warmupTimer
        interval: 1200
        repeat: false
        running: true
        onTriggered: {
            root.ensureSheetWindow();
            root.runCmd("python3 " + root.shellQuote(root.helperPath) + " --cached #w=" + Date.now());
            bgRefreshTimer.restart();
        }
    }

    Timer {
        id: bgRefreshTimer
        interval: 30
        repeat: false
        onTriggered: {
            root.refreshActiveApps();
            root.fetchWeatherIfStale(false);
        }
    }

    Timer {
        id: refreshAfterStopTimer
        interval: 450
        repeat: false
        onTriggered: root.refreshActiveApps()
    }

    function runCmd(cmd) {
        execSrc.connectSource(cmd);
    }

    function shellQuote(str) {
        return "'" + String(str).replace(/'/g, "'\\''") + "'";
    }

    function refreshActiveApps() {
        root.loadingApps = true;
        const cmd = "python3 " + shellQuote(root.helperPath) + " --list #t=" + Date.now();
        runCmd(cmd);
    }

    function activateTrayApp(app) {
        if (!app) {
            return;
        }
        if (app.openCmd && app.openCmd.length > 0) {
            root.closeSheet();
            runCmd("nohup " + shellQuote(app.openCmd) + " >/dev/null 2>&1 &");
            return;
        }
        if (app.service && app.path) {
            root.closeSheet();
            runCmd("python3 " + shellQuote(root.helperPath) + " --activate " + shellQuote(app.service) + " " + shellQuote(app.path));
        }
    }

    function stopTrayApp(app) {
        if (!app || !app.pid || app.pid <= 1) {
            return;
        }
        runCmd("python3 " + shellQuote(root.helperPath) + " --stop " + String(parseInt(app.pid, 10)));
        // Optimistically remove row & re-query shortly
        const next = [];
        for (let i = 0; i < root.trayApps.length; i++) {
            if (root.trayApps[i].pid !== app.pid) {
                next.push(root.trayApps[i]);
            }
        }
        root.trayApps = next;
        refreshAfterStopTimer.restart();
    }

    function wmoDescription(code) {
        const c = parseInt(code, 10);
        if (c === 0) return "Clear";
        if (c === 1 || c === 2) return "Partly cloudy";
        if (c === 3) return "Cloudy";
        if (c === 45 || c === 48) return "Fog";
        if (c >= 51 && c <= 57) return "Drizzle";
        if (c >= 61 && c <= 67) return "Rain";
        if (c >= 71 && c <= 77) return "Snow";
        if (c >= 80 && c <= 82) return "Showers";
        if (c >= 95) return "Storm";
        return "Mild";
    }

    function fetchWeatherIfStale(force) {
        const now = Date.now();
        if (!force && root.weatherLastFetchMs > 0 && (now - root.weatherLastFetchMs) < 900000) {
            return;
        }
        root.weatherLastFetchMs = now;
        const city = Plasmoid.configuration.weatherCity || "Kenitra";
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "https://api.open-meteo.com/v1/forecast?latitude=34.261&longitude=-6.5802&current=temperature_2m,weather_code&timezone=Africa%2FCasablanca");
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    const obj = JSON.parse(xhr.responseText);
                    if (obj && obj.current) {
                        const temp = Math.round(Number(obj.current.temperature_2m));
                        const desc = root.wmoDescription(obj.current.weather_code);
                        root.weatherSubtitle = city + " · " + temp + "°C · " + desc;
                    }
                } catch (e) {
                    // keep previous subtitle
                }
            }
        };
        xhr.send();
    }

    function ensureSheetWindow() {
        if (!root.sheetWin && sheetWinComponent.status === Component.Ready) {
            root.sheetWin = sheetWinComponent.createObject(root, {
                visualParent: root.buttonItem || root
            });
        }
        return root.sheetWin;
    }

    function toggleSheet() {
        const now = Date.now();
        if (now - root._lastToggleMs < 200) {
            return;
        }
        root._lastToggleMs = now;

        const win = root.ensureSheetWindow();
        if (!win) {
            return;
        }
        if (root.buttonItem) {
            win.visualParent = root.buttonItem;
        }
        const willOpen = !win.visible;
        if (willOpen) {
            root.currentView = "main";
            win.visible = true;
            win.requestActivate();
            bgRefreshTimer.restart();
        } else {
            win.visible = false;
        }
    }

    function closeSheet() {
        if (root.sheetWin) {
            root.sheetWin.visible = false;
        }
    }

    Connections {
        target: Plasmoid
        function onActivated() {
            root.toggleSheet();
        }
    }

    Component.onDestruction: {
        if (root.sheetWin) {
            root.sheetWin.visible = false;
            root.sheetWin.destroy();
            root.sheetWin = null;
        }
    }

    // Panel Trigger Button (clean minimal symbolic icon + subtle unread dot)
    fullRepresentation: Item {
        id: buttonRoot
        Layout.minimumWidth: 26
        Layout.preferredWidth: 32
        Layout.maximumWidth: 38
        Layout.fillHeight: true
        implicitWidth: 32
        implicitHeight: 28

        Component.onCompleted: {
            root.buttonItem = buttonRoot;
            if (root.sheetWin) {
                root.sheetWin.visualParent = buttonRoot;
            }
        }
        Component.onDestruction: {
            if (root.buttonItem === buttonRoot) {
                root.buttonItem = null;
            }
        }

        Item {
            anchors.centerIn: parent
            width: 22
            height: 22
            scale: btnArea.pressed ? 0.88 : (btnArea.containsMouse ? 1.08 : 1.0)
            Behavior on scale {
                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 17
                height: 17
                source: "view-list-icons-symbolic"
                isMask: true
                color: (root.sheetWin && root.sheetWin.visible) || btnArea.containsMouse
                    ? root.textPrimary
                    : root.textPrimary
            }

            // Tiny accent unread badge dot
            Rectangle {
                anchors.top: parent.top
                anchors.right: parent.right
                width: 6
                height: 6
                radius: 3
                visible: notifModel.count > 0
                color: root.accentColor
                border.width: 1
                border.color: root.surfaceRaw
            }
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleSheet()
        }
    }

    // Reusable Material 3 Outlined Stadium Pill Button
    component M3PillButton : Rectangle {
        id: pillBtn
        property string label: ""
        property bool destructive: false
        signal clicked()

        implicitHeight: 30
        implicitWidth: Math.max(66, pillText.implicitWidth + 28)
        Layout.preferredHeight: 30
        Layout.preferredWidth: implicitWidth
        radius: 15
        color: pillMa.containsMouse
            ? (pillBtn.destructive
                ? Qt.rgba(248 / 255, 81 / 255, 73 / 255, pillMa.pressed ? 0.24 : 0.14)
                : Qt.alpha(root.accentColor, pillMa.pressed ? 0.22 : 0.13))
            : "transparent"
        border.width: 1
        border.color: pillMa.containsMouse
            ? (pillBtn.destructive ? "#F85149" : Qt.alpha(root.accentColor, 0.70))
            : root.pillBorder

        Behavior on color { ColorAnimation { duration: 100 } }
        Behavior on border.color { ColorAnimation { duration: 100 } }

        Text {
            id: pillText
            anchors.centerIn: parent
            text: pillBtn.label
            color: pillMa.containsMouse
                ? (pillBtn.destructive ? "#FF8A80" : root.textPrimary)
                : root.textPrimary
            font.pixelSize: 12
            font.weight: Font.Medium
        }

        MouseArea {
            id: pillMa
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            onClicked: function(mouse) {
                mouse.accepted = true;
                pillBtn.clicked();
            }
        }
    }

    // Reusable Sheet Row
    component SheetRow : Rectangle {
        id: sRow
        property string iconName: "application-x-executable"
        property string titleText: ""
        property string subText: ""
        property string actionLabel: "Open"
        property bool actionDestructive: false
        property bool showAction: true
        signal rowClicked()
        signal actionClicked()

        Layout.fillWidth: true
        Layout.preferredHeight: 58
        radius: 16
        color: rowMa.containsMouse ? Qt.alpha(root.textPrimary, 0.06) : "transparent"

        Behavior on color { ColorAnimation { duration: 100 } }

        MouseArea {
            id: rowMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sRow.rowClicked()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: 18
                color: root.iconBg
                border.width: 1
                border.color: Qt.alpha(root.textPrimary, 0.07)

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    source: sRow.iconName
                    smooth: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: sRow.titleText
                    color: root.textPrimary
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: sRow.subText
                    color: root.textMuted
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }

            M3PillButton {
                visible: sRow.showAction
                label: sRow.actionLabel
                destructive: sRow.actionDestructive
                onClicked: sRow.actionClicked()
            }
        }
    }

    // Floating Material 3 Expressive Sheet (tightly-sized PlasmaCore.Dialog — zero fullscreen blur leak!)
    Component {
        id: sheetWinComponent

        PlasmaCore.Dialog {
            id: sheetWin
            visible: false
            location: PlasmaCore.Types.TopEdge
            type: PlasmaCore.Dialog.Normal
            backgroundHints: PlasmaCore.Dialog.NoBackground
            hideOnWindowDeactivate: true
            flags: Qt.WindowStaysOnTopHint

            mainItem: Item {
                id: winRoot
                implicitWidth: 360
                implicitHeight: Math.min(560, Math.max(190, mainCol.implicitHeight + 36))
                width: implicitWidth
                height: implicitHeight
                focus: true

                Keys.onEscapePressed: {
                    if (root.currentView !== "main") {
                        root.currentView = "main";
                    } else {
                        sheetWin.visible = false;
                    }
                }

                // Floating Opaque Obsidian Material 3 Card
                Rectangle {
                    id: card
                    anchors.fill: parent
                    radius: 28
                    color: root.cardBg
                    border.width: 1
                    border.color: root.cardBorder
                    clip: true

                    ColumnLayout {
                        id: mainCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 20
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.bottomMargin: 14
                        spacing: 12

                        // === HEADER (Centered Material 3 style, NO "Close popup" overlap) ===
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: headerTextCol.implicitHeight

                            // Back button (only visible in inline sub-views)
                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 32
                                height: 32
                                radius: 16
                                visible: root.currentView !== "main"
                                color: backMa.containsMouse ? root.hoverTint : root.iconBg
                                border.width: 1
                                border.color: root.cardBorder

                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: 16
                                    height: 16
                                    source: "go-previous-symbolic"
                                    isMask: true
                                    color: root.textPrimary
                                }

                                MouseArea {
                                    id: backMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.currentView = "main"
                                }
                            }

                            ColumnLayout {
                                id: headerTextCol
                                anchors.centerIn: parent
                                width: parent.width - (root.currentView !== "main" ? 90 : 24)
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: {
                                        if (root.currentView === "notifications") return "Notifications";
                                        if (root.currentView === "clipboard") return "Clipboard";
                                        if (root.currentView === "disks") return "Disks & Devices";
                                        return "Active apps";
                                    }
                                    color: root.textPrimary
                                    font.pixelSize: 18
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: {
                                        if (root.currentView === "notifications") return notifModel.count > 0 ? notifModel.count + " unread notification" + (notifModel.count === 1 ? "" : "s") : "You're all caught up.";
                                        if (root.currentView === "clipboard") return clipModel.count > 0 ? "Click any entry to copy." : "Clipboard history is empty.";
                                        if (root.currentView === "disks") return root.drivesSubtitle;
                                        return "Background services and status items.";
                                    }
                                    color: root.textSubtitle
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }

                            // Clear action pill on right inside Notifications/Clipboard sub-views
                            M3PillButton {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: (root.currentView === "notifications" && notifModel.count > 0)
                                      || (root.currentView === "clipboard" && clipModel.count > 0)
                                label: "Clear"
                                onClicked: {
                                    if (root.currentView === "notifications") {
                                        for (let i = notifModel.count - 1; i >= 0; i--) {
                                            notifModel.close(notifModel.index(i, 0));
                                        }
                                    } else if (root.currentView === "clipboard") {
                                        clipModel.clearHistory();
                                    }
                                }
                            }
                        }

                        // === MAIN VIEW ===
                        Flickable {
                            visible: root.currentView === "main"
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(418, mainListCol.implicitHeight)
                            contentWidth: width
                            contentHeight: mainListCol.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                                policy: QQC2.ScrollBar.AsNeeded
                                width: 4
                                contentItem: Rectangle {
                                    implicitWidth: 4
                                    radius: 2
                                    color: root.cardBorder
                                }
                                background: Item {}
                            }

                            ColumnLayout {
                                id: mainListCol
                                width: parent.width
                                spacing: 4

                                // Section 1: Live SNI / Background Apps
                                Repeater {
                                    model: root.trayApps

                                    delegate: SheetRow {
                                        required property var modelData
                                        iconName: String(modelData.icon || "application-x-executable")
                                        titleText: String(modelData.name || "Background app")
                                        subText: String(modelData.subtitle || "Active")
                                        actionLabel: modelData.canStop ? "Stop" : "Open"
                                        actionDestructive: Boolean(modelData.canStop)
                                        onRowClicked: root.activateTrayApp(modelData)
                                        onActionClicked: {
                                            if (modelData.canStop) {
                                                root.stopTrayApp(modelData);
                                            } else {
                                                root.activateTrayApp(modelData);
                                            }
                                        }
                                    }
                                }

                                // Subtle divider between live apps & utility rows
                                Rectangle {
                                    visible: root.trayApps.length > 0
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 1
                                    Layout.leftMargin: 12
                                    Layout.rightMargin: 12
                                    Layout.topMargin: 6
                                    Layout.bottomMargin: 6
                                    color: root.dividerColor
                                }

                                // Section 2: Utility & Status Items (no Control Center duplicates!)
                                SheetRow {
                                    iconName: notifModel.count > 0 ? "notification-active-symbolic" : "notifications-symbolic"
                                    titleText: "Notifications"
                                    subText: notifModel.count > 0
                                        ? (notifModel.count + " unread")
                                        : "All caught up"
                                    actionLabel: "Open"
                                    onRowClicked: root.currentView = "notifications"
                                    onActionClicked: root.currentView = "notifications"
                                }

                                SheetRow {
                                    iconName: "edit-paste-symbolic"
                                    titleText: "Clipboard"
                                    subText: root.clipSubtitle
                                    actionLabel: "Open"
                                    onRowClicked: root.currentView = "clipboard"
                                    onActionClicked: root.currentView = "clipboard"
                                }

                                SheetRow {
                                    iconName: "drive-removable-media-symbolic"
                                    titleText: "Disks & Devices"
                                    subText: root.drivesSubtitle
                                    actionLabel: "Open"
                                    onRowClicked: {
                                        if (root.removableDrives.length > 0) {
                                            root.currentView = "disks";
                                        } else {
                                            root.closeSheet();
                                            root.runCmd("nohup dolphin >/dev/null 2>&1 &");
                                        }
                                    }
                                    onActionClicked: {
                                        if (root.removableDrives.length > 0) {
                                            root.currentView = "disks";
                                        } else {
                                            root.closeSheet();
                                            root.runCmd("nohup dolphin >/dev/null 2>&1 &");
                                        }
                                    }
                                }

                                SheetRow {
                                    iconName: "kdeconnect-symbolic"
                                    titleText: "KDE Connect"
                                    subText: root.kdeConnectSubtitle
                                    actionLabel: "Open"
                                    onRowClicked: {
                                        root.closeSheet();
                                        root.runCmd("nohup kdeconnect-app >/dev/null 2>&1 &");
                                    }
                                    onActionClicked: {
                                        root.closeSheet();
                                        root.runCmd("nohup kdeconnect-app >/dev/null 2>&1 &");
                                    }
                                }

                                SheetRow {
                                    iconName: "weather-clear-night-symbolic"
                                    titleText: "Weather Report"
                                    subText: root.weatherSubtitle
                                    actionLabel: "Open"
                                    onRowClicked: {
                                        root.fetchWeatherIfStale(true);
                                    }
                                    onActionClicked: {
                                        root.closeSheet();
                                        root.runCmd("nohup xdg-open 'https://open-meteo.com' >/dev/null 2>&1 &");
                                    }
                                }
                            }
                        }

                        // === INLINE NOTIFICATIONS SUB-VIEW ===
                        Item {
                            visible: root.currentView === "notifications"
                            Layout.fillWidth: true
                            Layout.preferredHeight: notifModel.count === 0 ? 110 : Math.min(360, notifList.contentHeight + 4)

                            Text {
                                anchors.centerIn: parent
                                visible: notifModel.count === 0
                                text: "No unread notifications"
                                color: root.textMuted
                                font.pixelSize: 13
                            }

                            ListView {
                                id: notifList
                                anchors.fill: parent
                                visible: notifModel.count > 0
                                model: notifModel
                                spacing: 8
                                clip: true
                                delegate: Rectangle {
                                    required property int index
                                    required property string summary
                                    required property string body
                                    required property string applicationName
                                    width: ListView.view.width
                                    implicitHeight: nItemCol.implicitHeight + 20
                                    radius: 16
                                    color: root.iconBg
                                    border.width: 1
                                    border.color: root.dividerColor

                                    ColumnLayout {
                                        id: nItemCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 12
                                        spacing: 3

                                        RowLayout {
                                            Text {
                                                Layout.fillWidth: true
                                                text: summary || applicationName
                                                color: root.textPrimary
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }
                                            Item {
                                                Layout.preferredWidth: 20
                                                Layout.preferredHeight: 20

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "\u2715"
                                                    color: root.textMuted
                                                    font.pixelSize: 12
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: notifModel.close(notifModel.index(index, 0))
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            visible: body.length > 0
                                            text: body
                                            textFormat: Text.StyledText
                                            color: root.textMuted
                                            font.pixelSize: 12
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 3
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }

                        // === INLINE CLIPBOARD SUB-VIEW ===
                        Item {
                            visible: root.currentView === "clipboard"
                            Layout.fillWidth: true
                            Layout.preferredHeight: clipModel.count === 0 ? 110 : Math.min(360, clipList.contentHeight + 4)

                            Text {
                                anchors.centerIn: parent
                                visible: clipModel.count === 0
                                text: "Clipboard is empty"
                                color: root.textMuted
                                font.pixelSize: 13
                            }

                            ListView {
                                id: clipList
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
                                    height: 44
                                    radius: 14
                                    color: clipRowMa.containsMouse ? root.hoverTint : root.iconBg
                                    border.width: 1
                                    border.color: index === 0 ? Qt.alpha(root.accentColor, 0.55) : root.dividerColor

                                    Text {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        verticalAlignment: Text.AlignVCenter
                                        text: display.trim().replace(/\s+/g, " ").slice(0, 120)
                                        color: root.textPrimary
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }

                                    MouseArea {
                                        id: clipRowMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            clipModel.moveToTop(uuid);
                                            root.closeSheet();
                                        }
                                    }
                                }
                            }
                        }

                        // === INLINE DISKS SUB-VIEW ===
                        ColumnLayout {
                            visible: root.currentView === "disks"
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: root.removableDrives
                                delegate: SheetRow {
                                    required property var modelData
                                    iconName: "drive-removable-media-usb-symbolic"
                                    titleText: String(modelData.label || modelData.name || "Drive")
                                    subText: (modelData.size ? modelData.size : "") + (modelData.mountpoint ? " · Mounted" : " · Unmounted")
                                    actionLabel: "Open"
                                    onRowClicked: {
                                        root.closeSheet();
                                        const mp = String(modelData.mountpoint || "");
                                        root.runCmd("nohup dolphin " + (mp.length > 0 ? root.shellQuote(mp) : "") + " >/dev/null 2>&1 &");
                                    }
                                    onActionClicked: {
                                        root.closeSheet();
                                        const mp = String(modelData.mountpoint || "");
                                        root.runCmd("nohup dolphin " + (mp.length > 0 ? root.shellQuote(mp) : "") + " >/dev/null 2>&1 &");
                                    }
                                }
                            }
                        }

                        // === MINIMAL FOOTER ===
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            Layout.leftMargin: 8
                            Layout.rightMargin: 8
                            color: root.dividerColor
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28
                            Layout.leftMargin: 10
                            Layout.rightMargin: 8

                            Text {
                                Layout.fillWidth: true
                                text: root.trayApps.length + (root.trayApps.length === 1 ? " active app" : " active apps")
                                color: root.textDim
                                font.pixelSize: 11
                            }

                            RowLayout {
                                spacing: 5

                                Kirigami.Icon {
                                    Layout.preferredWidth: 13
                                    Layout.preferredHeight: 13
                                    source: "configure-symbolic"
                                    isMask: true
                                    color: settingsClickArea.containsMouse ? root.textPrimary : root.textMuted
                                }

                                Text {
                                    text: "Settings"
                                    color: settingsClickArea.containsMouse ? root.textPrimary : root.textMuted
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                            }
                        }
                    }

                    // Properly placed footer Settings click target (sibling outside Layout!)
                    MouseArea {
                        id: settingsClickArea
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.rightMargin: 14
                        anchors.bottomMargin: 10
                        width: 84
                        height: 30
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.closeSheet();
                            root.runCmd("nohup systemsettings >/dev/null 2>&1 &");
                        }
                    }
                }
            }
        }
    }
}
