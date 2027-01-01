import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.kicker as Kicker
import org.kde.plasma.private.sessions as Sessions
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    activationTogglesExpanded: false
    preferredRepresentation: fullRepresentation
    compactRepresentation: null

    readonly property color accentColor: Plasmoid.configuration.accentColor || Kirigami.Theme.highlightColor
    readonly property color secondaryAccent: Plasmoid.configuration.secondaryAccent || Qt.lighter(accentColor, 1.15)
    readonly property color surfaceBg: Plasmoid.configuration.surfaceColor || "#1E1E38"
    readonly property color surfaceElevated: Plasmoid.configuration.surfaceElevated || "#262646"
    readonly property color borderSubtle: Plasmoid.configuration.rimColor || "#383861"
    readonly property color textPrimary: Plasmoid.configuration.textColor || "#ECEBFF"
    readonly property color textSecondary: Plasmoid.configuration.mutedColor || "#A8A4CC"
    readonly property color textMuted: Qt.alpha(textSecondary, 0.78)
    readonly property bool isLightSurface: (0.299 * surfaceBg.r + 0.587 * surfaceBg.g + 0.114 * surfaceBg.b) > 0.58
    readonly property color onAccentColor: ((0.299 * accentColor.r + 0.587 * accentColor.g + 0.114 * accentColor.b) > 0.58) ? "#1E1E38" : "#FFFFFF"
    readonly property color surfaceHover: isLightSurface ? Qt.darker(surfaceElevated, 1.07) : Qt.lighter(surfaceElevated, 1.18)
    readonly property color chipBg: isLightSurface ? Qt.darker(surfaceElevated, 1.05) : Qt.lighter(surfaceBg, 1.24)
    readonly property color chipHover: isLightSurface ? Qt.darker(surfaceElevated, 1.12) : Qt.lighter(surfaceElevated, 1.26)
    readonly property color backdropDim: Qt.rgba(surfaceBg.r * 0.45, surfaceBg.g * 0.45, surfaceBg.b * 0.45, 0.58)

    readonly property var categoryTabs: [
        { id: "favorites",    label: "Favorites" },
        { id: "all",          label: "All" },
        { id: "productivity", label: "Productivity" },
        { id: "developing",   label: "Developing" },
        { id: "multimedia",   label: "Multimedia" },
        { id: "games",        label: "Games" },
        { id: "social",       label: "Social" },
        { id: "system",       label: "System" }
    ]

    readonly property bool defaultSpotlightMode: Plasmoid.configuration.spotlightMode !== false

    property Item buttonItem: null
    property var dashWin: null
    property double _lastToggleMs: 0

    property string activeTab: "favorites"
    property string searchQuery: ""
    property var allEntries: []
    property var activeEntries: []
    property int favVersion: 0
    property int runnerVersion: 0
    property bool docSearching: false
    property int docSearchSeq: 0
    property bool docSectionCollapsed: false
    property var _docReqMap: ({})

    readonly property var runnerMatches: {
        const _v = root.runnerVersion;
        return (runnerModel.count > 0) ? runnerModel.modelForRow(0) : null;
    }

    function isDocExplicitQuery(raw) {
        return /^doc(?:\s+|$)/i.test(String(raw || "").trim());
    }

    function extractDocQuery(raw) {
        const s = String(raw || "").trim();
        const m = s.match(/^doc(?:\s+(.*))?$/i);
        if (m) {
            return String(m[1] || "").trim();
        }
        return s;
    }

    function isLikelyMathQuery(q) {
        const s = String(q || "").trim();
        return s.length > 0 && /^[0-9+\-*/().,^\s=%]+$/.test(s);
    }

    function utf8ToHex(str) {
        const s = String(str || "");
        const encoded = unescape(encodeURIComponent(s));
        let out = "";
        for (let i = 0; i < encoded.length; i++) {
            const code = encoded.charCodeAt(i);
            out += (code < 16 ? "0" : "") + code.toString(16);
        }
        return out;
    }

    function shortDocPath(p) {
        const s = String(p || "");
        return s.replace(/^\/home\/[^\/]+/, "~");
    }

    function clearDocResults() {
        root.docSearchSeq += 1;
        root.docSearching = false;
        docDebounceTimer.stop();
        docResultsModel.clear();
    }

    function scheduleDocSearch(rawQuery) {
        const q = String(rawQuery || "").trim();
        const explicitDoc = root.isDocExplicitQuery(q);
        const docQ = root.extractDocQuery(q);

        docDebounceTimer.stop();
        root.docSearchSeq += 1;

        if (q.length === 0 || (explicitDoc && docQ.length < 2) || (!explicitDoc && (docQ.length < 3 || root.isLikelyMathQuery(docQ)))) {
            root.docSearching = false;
            docResultsModel.clear();
            return;
        }
        root.docSearching = true;
        docDebounceTimer.targetQuery = docQ;
        docDebounceTimer.targetSeq = root.docSearchSeq;
        docDebounceTimer.restart();
    }

    function openDocumentPath(filePath) {
        const p = String(filePath || "").trim();
        if (p.length === 0) {
            return;
        }
        const hex = root.utf8ToHex(p);
        fileOpenExec.connectSource('"$HOME/.local/bin/spotlight-doc-search" --open-hex ' + hex);
        root.closeLauncher();
    }

    function toggleDefaultSpotlightMode() {
        Plasmoid.configuration.spotlightMode = !root.defaultSpotlightMode;
    }

    Plasmoid.status: (root.dashWin && root.dashWin.visible)
        ? PlasmaCore.Types.RequiresAttentionStatus
        : PlasmaCore.Types.PassiveStatus

    function getFavoritesList() {
        const raw = Plasmoid.configuration.favorites;
        const out = [];
        if (raw && raw.length !== undefined) {
            for (let i = 0; i < raw.length; i++) {
                const s = String(raw[i] || "").trim();
                if (s.length > 0 && out.indexOf(s) < 0) {
                    out.push(s);
                }
            }
        }
        return out;
    }

    function isFavoriteKey(key) {
        if (!key || String(key).length === 0) {
            return false;
        }
        return getFavoritesList().indexOf(String(key)) >= 0;
    }

    function toggleFavoriteKey(key) {
        const k = String(key || "").trim();
        if (k.length === 0) {
            return;
        }
        const cur = getFavoritesList();
        const idx = cur.indexOf(k);
        const next = cur.slice();
        if (idx >= 0) {
            next.splice(idx, 1);
        } else {
            next.push(k);
        }
        Plasmoid.configuration.favorites = next;
        root.favVersion += 1;
        root.applyFilter();
    }

    function ensureDashWindow() {
        if (!root.dashWin && dashWinComponent.status === Component.Ready) {
            root.dashWin = dashWinComponent.createObject(root, {
                visualParent: root.buttonItem || root
            });
        }
        return root.dashWin;
    }

    function toggleLauncher() {
        const now = Date.now();
        if (now - root._lastToggleMs < 200) {
            return;
        }
        root._lastToggleMs = now;

        const win = root.ensureDashWindow();
        if (!win) {
            return;
        }
        if (root.buttonItem) {
            win.visualParent = root.buttonItem;
        }
        const willOpen = !win.visible;
        Qt.callLater(function() {
            if (willOpen) {
                win.prepareOpen();
                win.visible = true;
                win.requestActivate();
                win.focusSearch();
            } else {
                win.hideContextMenu();
                win.visible = false;
            }
        });
    }

    function closeLauncher() {
        if (root.dashWin) {
            root.dashWin.hideContextMenu();
            root.dashWin.visible = false;
        }
        root.clearDocResults();
        root.searchQuery = "";
        runnerModel.clear();
    }

    Connections {
        target: Plasmoid
        function onActivated() {
            root.toggleLauncher();
        }
    }

    Connections {
        target: Plasmoid.configuration
        function onFavoritesChanged() {
            root.favVersion += 1;
            root.applyFilter();
        }
    }

    Component.onDestruction: {
        if (root.dashWin) {
            root.dashWin.visible = false;
            root.dashWin.destroy();
            root.dashWin = null;
        }
    }

    fullRepresentation: Item {
        id: buttonRoot
        Layout.minimumWidth: 28
        Layout.minimumHeight: 24
        Layout.preferredWidth: 32
        Layout.preferredHeight: 28
        Layout.maximumWidth: 42
        Layout.fillHeight: true
        implicitWidth: 32
        implicitHeight: 28

        Component.onCompleted: {
            root.buttonItem = buttonRoot;
            if (root.dashWin) {
                root.dashWin.visualParent = buttonRoot;
            }
        }
        Component.onDestruction: {
            if (root.buttonItem === buttonRoot) {
                root.buttonItem = null;
            }
        }

        Kirigami.Icon {
            id: launcherIcon
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height, 24)
            height: width
            source: (Plasmoid.configuration.icon && Plasmoid.configuration.icon.length > 0)
                ? Plasmoid.configuration.icon
                : "/usr/share/icons/cachyos.svg"
            smooth: true
            scale: btnArea.pressed ? 0.88 : (btnArea.containsMouse ? 1.08 : 1.0)
            Behavior on scale {
                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
            }
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleLauncher()
        }
    }

    // Hidden Kicker data model
    Kicker.RootModel {
        id: rootModel
        autoPopulate: true
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showRecentFolders: false
        showPowerSession: false
        showRootSeparator: false
        showFavoritesPlaceholder: false
        flat: false
        sorted: true
        appletInterface: root

        onRefreshed: rebuildTimer.restart()
        onCountChanged: rebuildTimer.restart()
    }

    Kicker.RunnerModel {
        id: runnerModel
        appletInterface: root
        mergeResults: true
        runners: [
            "calculator",
            "krunner_services",
            "krunner_systemsettings",
            "krunner_shell",
            "unitconverter",
            "krunner_sessions",
            "krunner_powerdevil"
        ]
        query: root.isDocExplicitQuery(root.searchQuery) ? "" : root.searchQuery.trim()
        onCountChanged: root.runnerVersion += 1
        onResultsPresentChanged: root.runnerVersion += 1
        onQueryFinished: root.runnerVersion += 1
    }

    ListModel {
        id: docResultsModel
    }

    Timer {
        id: docDebounceTimer
        interval: 260
        repeat: false
        property string targetQuery: ""
        property int targetSeq: 0
        onTriggered: {
            if (targetSeq !== root.docSearchSeq) {
                return;
            }
            const hex = root.utf8ToHex(targetQuery);
            const cmd = '"$HOME/.local/bin/spotlight-doc-search" --limit 10 --timeout 2.0 --req ' + targetSeq + ' --hex ' + hex;
            const map = root._docReqMap;
            map[cmd] = targetSeq;
            root._docReqMap = map;
            docSearchExec.connectSource(cmd);
        }
    }

    Plasma5Support.DataSource {
        id: docSearchExec
        engine: "executable"
        onNewData: function(sourceName, data) {
            const reqSeq = root._docReqMap[sourceName];
            delete root._docReqMap[sourceName];
            disconnectSource(sourceName);

            if (reqSeq !== root.docSearchSeq) {
                return;
            }
            root.docSearching = false;
            docResultsModel.clear();

            const raw = String((data && data.stdout) ? data.stdout : "").trim();
            if (raw.length === 0) {
                return;
            }
            try {
                const parsed = JSON.parse(raw);
                if (!Array.isArray(parsed)) {
                    return;
                }
                for (let i = 0; i < parsed.length && i < 12; i++) {
                    const it = parsed[i];
                    if (!it || !it.path) {
                        continue;
                    }
                    docResultsModel.append({
                        title: String(it.title || ""),
                        filePath: String(it.path || ""),
                        shortPath: root.shortDocPath(it.path),
                        snippet: String(it.snippet || ""),
                        matchType: String(it.matchType || "text")
                    });
                }
                if (root.dashWin && docResultsModel.count > 0 && (root.isDocExplicitQuery(root.searchQuery) || !root.dashWin.hasAnyAppResults)) {
                    root.dashWin.activeSection = "docs";
                    root.dashWin.resetDocSelection();
                }
            } catch (e) {
                // Ignore malformed helper output gracefully
            }
        }
    }

    Plasma5Support.DataSource {
        id: fileOpenExec
        engine: "executable"
        onNewData: function(sourceName, data) {
            disconnectSource(sourceName);
        }
    }

    Sessions.SessionManagement {
        id: session
    }

    // Hidden collectors reading role names safely from each Kicker category submodel
    Item {
        id: modelCollectors
        visible: false

        Repeater {
            id: categoryRepeater
            model: rootModel

            delegate: Item {
                id: catHolder
                required property int index
                required property var model

                readonly property string catLabel: String(model.display || "")
                readonly property var subModel: rootModel.modelForRow(index)
                readonly property bool isAllAppsRow: {
                    const lower = catLabel.toLowerCase();
                    return lower === "all applications" || lower === "all apps";
                }
                property alias subRepeater: appSubRepeater

                Repeater {
                    id: appSubRepeater
                    model: catHolder.subModel

                    delegate: Item {
                        required property int index
                        required property var model

                        readonly property string appName: String(model.display || "")
                        readonly property var appIcon: model.decoration
                        readonly property string appDesc: String(model.description || "")
                        readonly property string appFavId: String(model.favoriteId || "")
                        readonly property string appUrl: String(model.url || "")
                        readonly property bool isSep: Boolean(model.isSeparator)
                        readonly property bool isChildContainer: Boolean(model.hasChildren)

                        Component.onCompleted: rebuildTimer.restart()
                    }

                    onCountChanged: rebuildTimer.restart()
                }

                Component.onCompleted: rebuildTimer.restart()
            }

            onCountChanged: rebuildTimer.restart()
        }
    }

    Timer {
        id: rebuildTimer
        interval: 60
        repeat: false
        onTriggered: root.rebuildCatalog()
    }

    ListModel {
        id: displayModel
    }

    function mapCategoryBuckets(catLabel, appName, appDesc, appFavId) {
        const cat = String(catLabel || "").toLowerCase();
        const txt = (String(appName || "") + " " + String(appDesc || "") + " " + String(appFavId || "")).toLowerCase();
        const buckets = [];

        function add(b) {
            if (buckets.indexOf(b) < 0) {
                buckets.push(b);
            }
        }

        function hasAny(hay, list) {
            for (let i = 0; i < list.length; i++) {
                if (hay.indexOf(list[i]) >= 0) {
                    return true;
                }
            }
            return false;
        }

        // Developing
        if (hasAny(cat, ["develop", "programming", "science", "education"]) ||
            hasAny(txt, ["antigravity", "vscode", "visual studio", "cursor", "konsole", "alacritty", "kitty", "wezterm", "ghostty", "terminal", "neovim", "nvim", "vim", "git", "docker", "qtcreator", "cmake", "android studio", "postman", "dbeaver", "zed", "kate", "kdevelop", "intellij", "pycharm", "webstorm"])) {
            add("developing");
        }

        // Multimedia
        if (hasAny(cat, ["multimedia", "audio", "video", "graphic", "photo", "sound", "music"]) ||
            hasAny(txt, ["vlc", "mpv", "obs", "blender", "gimp", "inkscape", "krita", "kdenlive", "audacity", "spotify", "elisa", "haruna", "gwenview", "loupe", "camera", "music", "youtube", "ffmpeg", "handbrake", "shotcut", "spectacle"])) {
            add("multimedia");
        }

        // Games
        if (hasAny(cat, ["game"]) ||
            hasAny(txt, ["steam", "lutris", "heroic", "bottles", "retroarch", "proton", "mangohud", "minecraft", "prism", "wine", "emulator", "pcsx2", "dolphin-emu", "rpcs3", "ryujinx", "godot"])) {
            add("games");
        }

        // Social
        if (hasAny(cat, ["chat", "messaging", "social", "communication"]) ||
            hasAny(txt, ["discord", "vesktop", "telegram", "whatsapp", "signal", "slack", "element", "matrix", "teams", "zoom", "thunderbird", "kmail", "ecosystem", "kde connect", "kdeconnect", "irc", "skype", "viber", "messenger"])) {
            add("social");
        }

        // System
        if (hasAny(cat, ["system", "setting", "admin", "preference", "hardware", "monitor"]) ||
            hasAny(txt, ["settings", "discover", "octopi", "cachy", "iron studio", "dynamic island", "partition", "btop", "htop", "ksysguard", "firewall", "timeshift", "btrfs", "printer", "kwallet", "info center", "grub", "systemd", "nvidia", "bluetooth", "network manager", "plasma"])) {
            add("system");
        }

        // Productivity (Office, browsers, files, utilities, notes)
        if (hasAny(cat, ["office", "productivity", "internet", "network", "web", "utilit", "accessor"]) ||
            hasAny(txt, ["firefox", "chromium", "chrome", "brave", "zen browser", "vivaldi", "librewolf", "tor browser", "libreoffice", "onlyoffice", "obsidian", "notion", "calendar", "calculator", "kcalc", "okular", "evince", "dolphin", "ark", "weather", "iron weather", "notes", "clock", "files", "pdf", "writer", "calc", "impress", "browser"])) {
            add("productivity");
        }

        if (buckets.length === 0) {
            add("productivity");
        }
        return buckets;
    }

    function launchRunnerMatch(rowIndex) {
        const rm = root.runnerMatches;
        if (!rm || rowIndex < 0 || rowIndex >= rm.count) {
            return;
        }
        root.closeLauncher();
        rm.trigger(rowIndex, "", null);
    }

    function rebuildCatalog() {
        const byKey = {};
        const collected = [];
        const catCount = categoryRepeater.count;

        for (let i = 0; i < catCount; i++) {
            const catItem = categoryRepeater.itemAt(i);
            if (!catItem || !catItem.subModel || catItem.isAllAppsRow) {
                continue;
            }
            const subRepeater = catItem.subRepeater;
            if (!subRepeater || subRepeater.count === undefined) {
                continue;
            }
            for (let r = 0; r < subRepeater.count; r++) {
                const appItem = subRepeater.itemAt(r);
                if (!appItem || appItem.isSep || appItem.isChildContainer) {
                    continue;
                }
                const name = appItem.appName.trim();
                if (name.length === 0) {
                    continue;
                }
                const key = (appItem.appFavId.length > 0)
                    ? appItem.appFavId
                    : ((appItem.appUrl.length > 0) ? appItem.appUrl : name.toLowerCase());
                const appBuckets = mapCategoryBuckets(catItem.catLabel, name, appItem.appDesc, key);
                if (byKey[key]) {
                    for (let bi = 0; bi < appBuckets.length; bi++) {
                        if (byKey[key].buckets.indexOf(appBuckets[bi]) < 0) {
                            byKey[key].buckets.push(appBuckets[bi]);
                        }
                    }
                    continue;
                }
                const entry = {
                    key: key,
                    name: name,
                    icon: appItem.appIcon,
                    description: appItem.appDesc,
                    category: catItem.catLabel,
                    buckets: appBuckets,
                    srcModel: catItem.subModel,
                    srcRow: appItem.index
                };
                byKey[key] = entry;
                collected.push(entry);
            }
        }

        for (let i = 0; i < catCount; i++) {
            const catItem = categoryRepeater.itemAt(i);
            if (!catItem || !catItem.subModel || !catItem.isAllAppsRow) {
                continue;
            }
            const subRepeater = catItem.subRepeater;
            if (!subRepeater || subRepeater.count === undefined) {
                continue;
            }
            for (let r = 0; r < subRepeater.count; r++) {
                const appItem = subRepeater.itemAt(r);
                if (!appItem || appItem.isSep || appItem.isChildContainer) {
                    continue;
                }
                const name = appItem.appName.trim();
                if (name.length === 0) {
                    continue;
                }
                const key = (appItem.appFavId.length > 0)
                    ? appItem.appFavId
                    : ((appItem.appUrl.length > 0) ? appItem.appUrl : name.toLowerCase());
                if (byKey[key]) {
                    continue;
                }
                const entry = {
                    key: key,
                    name: name,
                    icon: appItem.appIcon,
                    description: appItem.appDesc,
                    category: "All",
                    buckets: mapCategoryBuckets("", name, appItem.appDesc, key),
                    srcModel: catItem.subModel,
                    srcRow: appItem.index
                };
                byKey[key] = entry;
                collected.push(entry);
            }
        }

        collected.sort(function(a, b) {
            return a.name.toLowerCase().localeCompare(b.name.toLowerCase());
        });

        root.allEntries = collected;
        root.applyFilter();
    }

    function applyFilter() {
        const q = root.searchQuery.trim().toLowerCase();
        const tab = root.activeTab;
        const src = root.allEntries;
        const out = [];

        if (tab === "favorites" && q.length === 0) {
            const favs = root.getFavoritesList();
            const mapByKey = {};
            for (let i = 0; i < src.length; i++) {
                mapByKey[src[i].key] = src[i];
            }
            for (let k = 0; k < favs.length; k++) {
                if (mapByKey[favs[k]]) {
                    out.push(mapByKey[favs[k]]);
                }
            }
        } else {
            for (let i = 0; i < src.length; i++) {
                const e = src[i];
                if (q.length > 0) {
                    const hay = (e.name + " " + e.description + " " + e.category).toLowerCase();
                    if (hay.indexOf(q) < 0) {
                        continue;
                    }
                } else if (tab !== "all") {
                    if (e.buckets.indexOf(tab) < 0) {
                        continue;
                    }
                }
                out.push(e);
            }
        }

        root.activeEntries = out;
        displayModel.clear();
        for (let j = 0; j < out.length; j++) {
            const item = out[j];
            displayModel.append({
                appKey: item.key,
                name: item.name,
                description: item.description,
                category: item.category,
                entryIndex: j
            });
        }
        if (root.dashWin) {
            root.dashWin.resetGridScroll();
        }
    }

    function launchEntry(entry) {
        if (!entry || !entry.srcModel) {
            return;
        }
        root.closeLauncher();
        entry.srcModel.trigger(entry.srcRow, "", null);
    }

    function launchCurrentOrIndex(idx) {
        if (idx >= 0 && idx < root.activeEntries.length) {
            root.launchEntry(root.activeEntries[idx]);
        }
    }

    function selectTab(tabId) {
        root.activeTab = tabId;
        root.applyFilter();
        if (root.dashWin) {
            root.dashWin.hideContextMenu();
            root.dashWin.focusSearch();
        }
    }

    function cycleTab(delta) {
        const tabs = root.categoryTabs;
        let idx = 0;
        for (let i = 0; i < tabs.length; i++) {
            if (tabs[i].id === root.activeTab) {
                idx = i;
                break;
            }
        }
        idx = (idx + delta + tabs.length) % tabs.length;
        root.selectTab(tabs[idx].id);
    }

    onSearchQueryChanged: {
        root.applyFilter();
        root.scheduleDocSearch(root.searchQuery);
    }

    Component {
        id: dashWinComponent

        Kicker.DashboardWindow {
            id: launcherWin
            visible: false
            backgroundColor: root.backdropDim

            property bool expandedToGrid: !root.defaultSpotlightMode
            property string activeSection: "apps"

            readonly property bool hasQuery: root.searchQuery.trim().length > 0
            readonly property bool explicitDocMode: root.isDocExplicitQuery(root.searchQuery)
            readonly property bool isSpotlightCompact: !expandedToGrid && !hasQuery
            readonly property bool isSpotlightSearch: !expandedToGrid && hasQuery
            readonly property bool hasRunnerResults: !explicitDocMode && Boolean(root.runnerMatches && root.runnerMatches.count > 0)
            readonly property bool hasAnyAppResults: !explicitDocMode && (hasRunnerResults || displayModel.count > 0)
            readonly property bool showDocsSection: isSpotlightSearch && (explicitDocMode || root.docSearching || docResultsModel.count > 0)
            readonly property bool docsExpanded: explicitDocMode || !root.docSectionCollapsed
            readonly property int appRowCount: explicitDocMode ? 0 : (hasRunnerResults ? Math.min(6, root.runnerMatches.count) : Math.min(6, displayModel.count))
            readonly property int docRowCount: (showDocsSection && docsExpanded) ? Math.min(explicitDocMode ? 8 : 5, docResultsModel.count) : 0
            readonly property int appBlockHeight: explicitDocMode ? 0 : (appRowCount > 0 ? (appRowCount * 54) : (showDocsSection ? 0 : 72))
            readonly property int docHeaderHeight: showDocsSection ? 32 : 0
            readonly property int docListHeight: (showDocsSection && docsExpanded)
                ? (docRowCount > 0 ? (docRowCount * 54) : (explicitDocMode ? 64 : 0))
                : 0
            readonly property int resultsBodyHeight: Math.max(68, appBlockHeight + docHeaderHeight + docListHeight + ((showDocsSection && appBlockHeight > 0) ? 10 : 0))

            onVisibleChanged: {
                if (!visible) {
                    ctxMenu.visible = false;
                    root.clearDocResults();
                    searchField.text = "";
                    root.searchQuery = "";
                    runnerModel.clear();
                    activeSection = "apps";
                }
            }

            function prepareOpen() {
                ctxMenu.visible = false;
                root.clearDocResults();
                root.searchQuery = "";
                searchField.text = "";
                runnerModel.clear();
                expandedToGrid = !root.defaultSpotlightMode;
                activeSection = "apps";
                spotlightList.currentIndex = 0;
                docList.currentIndex = 0;
                root.rebuildCatalog();
                root.activeTab = (root.getFavoritesList().length > 0) ? "favorites" : "all";
                root.applyFilter();
                resetGridScroll();
            }

            function hideContextMenu() {
                ctxMenu.visible = false;
            }

            function resetDocSelection() {
                docList.currentIndex = (docList.count > 0) ? 0 : -1;
                docList.contentY = 0;
            }

            function resetGridScroll() {
                appGrid.currentIndex = (appGrid.count > 0) ? 0 : -1;
                appGrid.contentY = 0;
                spotlightList.currentIndex = 0;
                spotlightList.contentY = 0;
            }

            function focusSearch() {
                Qt.callLater(function() {
                    searchField.forceActiveFocus();
                });
            }

            onKeyEscapePressed: {
                if (ctxMenu.visible) {
                    ctxMenu.visible = false;
                    focusSearch();
                } else if (searchField.text.length > 0) {
                    searchField.text = "";
                    root.searchQuery = "";
                    focusSearch();
                } else {
                    launcherWin.visible = false;
                }
            }

            Item {
                id: winRoot
                anchors.fill: parent

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (ctxMenu.visible) {
                            ctxMenu.visible = false;
                        } else {
                            launcherWin.visible = false;
                        }
                    }
                }

                // Centered floating opaque obsidian card (smooth Spotlight <-> Grid resize, zero shaders)
                Rectangle {
                    id: card
                    x: Math.round((parent.width - width) / 2)
                    y: launcherWin.expandedToGrid
                        ? Math.round((parent.height - height) / 2)
                        : (launcherWin.hasQuery
                            ? Math.round(Math.max(44, parent.height * 0.14))
                            : Math.round(parent.height * 0.24))
                    width: launcherWin.expandedToGrid
                        ? Math.min(900, Math.max(620, parent.width - 72))
                        : Math.min(680, Math.max(460, parent.width - 80))
                    height: launcherWin.expandedToGrid
                        ? Math.min(600, Math.max(440, parent.height - 96))
                        : (launcherWin.isSpotlightCompact
                            ? 76
                            : Math.min(Math.min(580, parent.height - 88), 124 + launcherWin.resultsBodyHeight))
                    radius: launcherWin.isSpotlightCompact ? 28 : 24
                    color: Qt.alpha(root.surfaceBg, 0.98)
                    border.width: 1
                    border.color: launcherWin.isSpotlightCompact
                        ? Qt.alpha(root.accentColor, 0.30)
                        : root.borderSubtle
                    clip: true

                    Behavior on width { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Behavior on y { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 28
                        anchors.rightMargin: 28
                        height: 1
                        color: Qt.alpha(root.textPrimary, 0.05)
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: function(mouse) {
                            if (ctxMenu.visible) {
                                ctxMenu.visible = false;
                            }
                            mouse.accepted = true;
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: launcherWin.isSpotlightCompact ? 15 : 22
                        anchors.rightMargin: launcherWin.isSpotlightCompact ? 15 : 22
                        anchors.topMargin: launcherWin.isSpotlightCompact ? 14 : 18
                        anchors.bottomMargin: launcherWin.isSpotlightCompact ? 14 : 14
                        spacing: launcherWin.isSpotlightCompact ? 0 : 12

                        // 1. Top Pill Search Bar + Spotlight/Grid Toggle Controls (with smooth search-expand pop)
                        Rectangle {
                            id: searchBox
                            Layout.fillWidth: true
                            Layout.preferredHeight: 48
                            radius: 24
                            color: root.surfaceElevated
                            border.width: searchField.activeFocus ? 1.5 : 1
                            border.color: searchField.activeFocus
                                ? Qt.alpha(root.accentColor, 0.72)
                                : root.borderSubtle
                            scale: searchField.activeFocus ? 1.0 : 0.985

                            Behavior on scale {
                                NumberAnimation { duration: 170; easing.type: Easing.OutBack }
                            }

                            Behavior on border.color {
                                ColorAnimation { duration: 140 }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 8
                                spacing: 8

                                Kirigami.Icon {
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    source: "edit-find-symbolic"
                                    isMask: true
                                    color: searchField.activeFocus ? root.accentColor : root.textSecondary
                                }

                                QQC2.TextField {
                                    id: searchField
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    background: Item {}
                                    verticalAlignment: TextInput.AlignVCenter
                                    placeholderText: "Search apps, docs (doc …), calculate (12*45)…"
                                    placeholderTextColor: root.textMuted
                                    color: root.textPrimary
                                    font.pixelSize: 14
                                    selectionColor: Qt.alpha(root.accentColor, 0.35)
                                    selectedTextColor: root.textPrimary
                                    leftPadding: 0
                                    rightPadding: 0

                                    onTextChanged: {
                                        ctxMenu.visible = false;
                                        root.searchQuery = text;
                                        spotlightList.currentIndex = 0;
                                        launcherWin.activeSection = root.isDocExplicitQuery(text) ? "docs" : "apps";
                                    }

                                    Keys.onReturnPressed: {
                                        if (ctxMenu.visible) {
                                            ctxMenu.visible = false;
                                            return;
                                        }
                                        if (launcherWin.isSpotlightSearch) {
                                            if (launcherWin.activeSection === "docs" || launcherWin.explicitDocMode || !launcherWin.hasAnyAppResults) {
                                                const dIdx = docList.currentIndex >= 0 ? docList.currentIndex : 0;
                                                if (dIdx >= 0 && dIdx < docResultsModel.count) {
                                                    root.openDocumentPath(docResultsModel.get(dIdx).filePath);
                                                    return;
                                                }
                                            }
                                            if (launcherWin.hasRunnerResults) {
                                                root.launchRunnerMatch(spotlightList.currentIndex >= 0 ? spotlightList.currentIndex : 0);
                                            } else {
                                                root.launchCurrentOrIndex(spotlightList.currentIndex >= 0 ? spotlightList.currentIndex : 0);
                                            }
                                        } else if (launcherWin.hasQuery && appGrid.count === 0 && launcherWin.hasRunnerResults) {
                                            root.launchRunnerMatch(0);
                                        } else {
                                            root.launchCurrentOrIndex(appGrid.currentIndex >= 0 ? appGrid.currentIndex : 0);
                                        }
                                    }
                                    Keys.onEnterPressed: {
                                        if (ctxMenu.visible) {
                                            ctxMenu.visible = false;
                                            return;
                                        }
                                        if (launcherWin.isSpotlightSearch) {
                                            if (launcherWin.activeSection === "docs" || launcherWin.explicitDocMode || !launcherWin.hasAnyAppResults) {
                                                const dIdx = docList.currentIndex >= 0 ? docList.currentIndex : 0;
                                                if (dIdx >= 0 && dIdx < docResultsModel.count) {
                                                    root.openDocumentPath(docResultsModel.get(dIdx).filePath);
                                                    return;
                                                }
                                            }
                                            if (launcherWin.hasRunnerResults) {
                                                root.launchRunnerMatch(spotlightList.currentIndex >= 0 ? spotlightList.currentIndex : 0);
                                            } else {
                                                root.launchCurrentOrIndex(spotlightList.currentIndex >= 0 ? spotlightList.currentIndex : 0);
                                            }
                                        } else if (launcherWin.hasQuery && appGrid.count === 0 && launcherWin.hasRunnerResults) {
                                            root.launchRunnerMatch(0);
                                        } else {
                                            root.launchCurrentOrIndex(appGrid.currentIndex >= 0 ? appGrid.currentIndex : 0);
                                        }
                                    }

                                    Keys.onEscapePressed: {
                                        if (ctxMenu.visible) {
                                            ctxMenu.visible = false;
                                        } else if (text.length > 0) {
                                            root.clearDocResults();
                                            text = "";
                                            root.searchQuery = "";
                                            launcherWin.activeSection = "apps";
                                        } else {
                                            launcherWin.visible = false;
                                        }
                                    }

                                    Keys.onDownPressed: {
                                        if (launcherWin.isSpotlightSearch) {
                                            const docsAvail = launcherWin.showDocsSection && launcherWin.docsExpanded && docList.count > 0;
                                            if (launcherWin.activeSection === "apps" && !launcherWin.explicitDocMode && spotlightList.count > 0) {
                                                if (spotlightList.currentIndex < spotlightList.count - 1) {
                                                    spotlightList.currentIndex += 1;
                                                    spotlightList.positionViewAtIndex(spotlightList.currentIndex, ListView.Contain);
                                                } else if (docsAvail) {
                                                    launcherWin.activeSection = "docs";
                                                    docList.currentIndex = 0;
                                                    docList.positionViewAtIndex(0, ListView.Contain);
                                                }
                                                return;
                                            }
                                            if (docsAvail) {
                                                launcherWin.activeSection = "docs";
                                                const nextD = docList.currentIndex < 0 ? 0 : Math.min(docList.count - 1, docList.currentIndex + 1);
                                                docList.currentIndex = nextD;
                                                docList.positionViewAtIndex(nextD, ListView.Contain);
                                            }
                                            return;
                                        }
                                        if (appGrid.count === 0) return;
                                        const cols = Math.max(1, Math.floor(appGrid.width / appGrid.cellWidth));
                                        const next = appGrid.currentIndex < 0 ? 0 : Math.min(appGrid.count - 1, appGrid.currentIndex + cols);
                                        appGrid.currentIndex = next;
                                        appGrid.positionViewAtIndex(next, GridView.Contain);
                                    }

                                    Keys.onUpPressed: {
                                        if (launcherWin.isSpotlightSearch) {
                                            if (launcherWin.activeSection === "docs" && docList.count > 0) {
                                                if (docList.currentIndex > 0) {
                                                    docList.currentIndex -= 1;
                                                    docList.positionViewAtIndex(docList.currentIndex, ListView.Contain);
                                                } else if (!launcherWin.explicitDocMode && spotlightList.count > 0) {
                                                    launcherWin.activeSection = "apps";
                                                    spotlightList.currentIndex = spotlightList.count - 1;
                                                    spotlightList.positionViewAtIndex(spotlightList.currentIndex, ListView.Contain);
                                                }
                                                return;
                                            }
                                            if (!launcherWin.explicitDocMode && spotlightList.count > 0) {
                                                const prev = Math.max(0, spotlightList.currentIndex - 1);
                                                spotlightList.currentIndex = prev;
                                                spotlightList.positionViewAtIndex(prev, ListView.Contain);
                                            }
                                            return;
                                        }
                                        if (appGrid.count === 0) return;
                                        const cols = Math.max(1, Math.floor(appGrid.width / appGrid.cellWidth));
                                        const prev = appGrid.currentIndex < 0 ? 0 : Math.max(0, appGrid.currentIndex - cols);
                                        appGrid.currentIndex = prev;
                                        appGrid.positionViewAtIndex(prev, GridView.Contain);
                                    }

                                    Keys.onRightPressed: {
                                        if (launcherWin.expandedToGrid && cursorPosition === text.length && appGrid.count > 0) {
                                            const next = Math.min(appGrid.count - 1, appGrid.currentIndex + 1);
                                            appGrid.currentIndex = next;
                                            appGrid.positionViewAtIndex(next, GridView.Contain);
                                        }
                                    }

                                    Keys.onLeftPressed: {
                                        if (launcherWin.expandedToGrid && cursorPosition === 0 && appGrid.count > 0) {
                                            const prev = Math.max(0, appGrid.currentIndex - 1);
                                            appGrid.currentIndex = prev;
                                            appGrid.positionViewAtIndex(prev, GridView.Contain);
                                        }
                                    }

                                    Keys.onTabPressed: function(event) {
                                        if (!launcherWin.expandedToGrid) {
                                            launcherWin.expandedToGrid = true;
                                            launcherWin.focusSearch();
                                        } else {
                                            root.cycleTab((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                                        }
                                        event.accepted = true;
                                    }

                                    Keys.onPressed: function(event) {
                                        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_G) {
                                            launcherWin.expandedToGrid = !launcherWin.expandedToGrid;
                                            event.accepted = true;
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    radius: 14
                                    visible: searchField.text.length > 0
                                    color: clearArea.containsMouse ? root.chipHover : "transparent"

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        width: 14
                                        height: 14
                                        source: "edit-clear-symbolic"
                                        isMask: true
                                        color: root.textSecondary
                                    }

                                    MouseArea {
                                        id: clearArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            searchField.text = "";
                                            root.searchQuery = "";
                                            launcherWin.focusSearch();
                                        }
                                    }
                                }

                                // Default open mode preference toggle (persisted spotlightMode)
                                Rectangle {
                                    Layout.preferredWidth: 30
                                    Layout.preferredHeight: 30
                                    radius: 15
                                    color: defModeArea.containsMouse
                                        ? root.chipHover
                                        : (root.defaultSpotlightMode ? Qt.alpha(root.accentColor, 0.14) : "transparent")
                                    border.width: 1
                                    border.color: root.defaultSpotlightMode ? Qt.alpha(root.accentColor, 0.42) : "transparent"

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        width: 15
                                        height: 15
                                        source: root.defaultSpotlightMode ? "view-list-symbolic" : "view-app-grid-symbolic"
                                        isMask: true
                                        color: root.defaultSpotlightMode ? root.accentColor : root.textSecondary
                                    }

                                    MouseArea {
                                        id: defModeArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.toggleDefaultSpotlightMode();
                                            launcherWin.focusSearch();
                                        }
                                    }

                                    QQC2.ToolTip.visible: defModeArea.containsMouse
                                    QQC2.ToolTip.delay: 250
                                    QQC2.ToolTip.text: root.defaultSpotlightMode
                                        ? "Default: Spotlight Pill (click for Grid default)"
                                        : "Default: Full Grid (click for Spotlight default)"
                                }

                                // Expand / Collapse Grid toggle button
                                Rectangle {
                                    Layout.preferredHeight: 32
                                    Layout.preferredWidth: expandRow.implicitWidth + 20
                                    radius: 16
                                    color: launcherWin.expandedToGrid
                                        ? Qt.alpha(root.accentColor, 0.18)
                                        : (expandArea.containsMouse ? root.chipHover : root.chipBg)
                                    border.width: 1
                                    border.color: (launcherWin.expandedToGrid || expandArea.containsMouse)
                                        ? Qt.alpha(root.accentColor, 0.52)
                                        : root.borderSubtle

                                    RowLayout {
                                        id: expandRow
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Kirigami.Icon {
                                            Layout.preferredWidth: 14
                                            Layout.preferredHeight: 14
                                            source: launcherWin.expandedToGrid ? "go-up-symbolic" : "view-grid-symbolic"
                                            isMask: true
                                            color: launcherWin.expandedToGrid ? root.accentColor : root.textPrimary
                                        }

                                        Text {
                                            text: launcherWin.expandedToGrid ? "Compact" : "Apps"
                                            color: root.textPrimary
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    MouseArea {
                                        id: expandArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            launcherWin.expandedToGrid = !launcherWin.expandedToGrid;
                                            launcherWin.focusSearch();
                                        }
                                    }
                                }
                            }
                        }

                        // 1b. Spotlight Universal Live Search Results (KRunner / fallback apps)
                        Item {
                            id: spotlightPanel
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: launcherWin.isSpotlightSearch
                            opacity: visible ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 8

                                ListView {
                                    id: spotlightList
                                    visible: !launcherWin.explicitDocMode && (count > 0 || !launcherWin.showDocsSection)
                                    Layout.fillWidth: true
                                    Layout.fillHeight: !launcherWin.showDocsSection || !launcherWin.docsExpanded || docResultsModel.count === 0
                                    Layout.preferredHeight: Math.min(launcherWin.showDocsSection ? 220 : 420, Math.max(0, launcherWin.appBlockHeight))
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds
                                    spacing: 4
                                    model: launcherWin.explicitDocMode ? null : (launcherWin.hasRunnerResults ? root.runnerMatches : displayModel)

                                    QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                                        policy: QQC2.ScrollBar.AsNeeded
                                        width: 4
                                        contentItem: Rectangle {
                                            implicitWidth: 4
                                            radius: 2
                                            color: root.borderSubtle
                                        }
                                        background: Item {}
                                    }

                                    delegate: Rectangle {
                                        id: resRow
                                        required property int index
                                        required property var model

                                        readonly property bool isRunner: launcherWin.hasRunnerResults
                                        readonly property bool isCur: launcherWin.activeSection === "apps" && spotlightList.currentIndex === index
                                        readonly property string rTitle: String(model.display || model.name || "")
                                        readonly property string rSub: String(model.subtext || model.description || "")
                                        readonly property string rCat: String(model.category || "")
                                        readonly property var rIcon: {
                                            if (isRunner && model.decoration !== undefined && model.decoration !== null) {
                                                return model.decoration;
                                            }
                                            if (!isRunner && model.entryIndex !== undefined && model.entryIndex >= 0 && model.entryIndex < root.activeEntries.length) {
                                                return root.activeEntries[model.entryIndex].icon;
                                            }
                                            return "application-x-executable";
                                        }

                                        width: spotlightList.width
                                        height: 50
                                        radius: 14
                                        color: isCur
                                            ? Qt.alpha(root.accentColor, 0.16)
                                            : (resArea.containsMouse ? root.surfaceHover : "transparent")
                                        border.width: 1
                                        border.color: isCur
                                            ? Qt.alpha(root.accentColor, 0.50)
                                            : "transparent"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 12

                                            Kirigami.Icon {
                                                Layout.preferredWidth: 28
                                                Layout.preferredHeight: 28
                                                source: resRow.rIcon
                                                smooth: true
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: resRow.rTitle
                                                    color: root.textPrimary
                                                    font.pixelSize: 13
                                                    font.weight: resRow.isCur ? Font.DemiBold : Font.Medium
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    visible: resRow.rSub.length > 0 && resRow.rSub !== resRow.rTitle
                                                    text: resRow.rSub
                                                    color: root.textSecondary
                                                    font.pixelSize: 11
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            Rectangle {
                                                visible: resRow.rCat.length > 0
                                                radius: 8
                                                color: root.chipBg
                                                border.width: 1
                                                border.color: root.borderSubtle
                                                Layout.preferredHeight: 22
                                                Layout.preferredWidth: catBadgeLbl.implicitWidth + 14

                                                Text {
                                                    id: catBadgeLbl
                                                    anchors.centerIn: parent
                                                    text: resRow.rCat
                                                    color: root.textSecondary
                                                    font.pixelSize: 10
                                                }
                                            }

                                            Text {
                                                visible: resRow.isCur
                                                text: "\u21b5"
                                                color: root.accentColor
                                                font.pixelSize: 13
                                                font.weight: Font.Bold
                                            }
                                        }

                                        MouseArea {
                                            id: resArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: {
                                                launcherWin.activeSection = "apps";
                                                spotlightList.currentIndex = resRow.index;
                                            }
                                            onClicked: {
                                                if (resRow.isRunner) {
                                                    root.launchRunnerMatch(resRow.index);
                                                } else {
                                                    root.launchCurrentOrIndex(resRow.index);
                                                }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 16
                                    Layout.bottomMargin: 16
                                    visible: !launcherWin.explicitDocMode && spotlightList.count === 0 && !launcherWin.showDocsSection
                                    text: runnerModel.querying ? "Searching…" : "No matching apps, calculations, or commands"
                                    color: root.textSecondary
                                    font.pixelSize: 13
                                }

                                // Collapsible Baloo-Free Documents Section (rga/rg/docx/odt)
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 1
                                    visible: launcherWin.showDocsSection && !launcherWin.explicitDocMode && spotlightList.count > 0
                                    color: root.borderSubtle
                                }

                                Rectangle {
                                    id: docSectionHeader
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 28
                                    visible: launcherWin.showDocsSection
                                    radius: 9
                                    color: docHdrArea.containsMouse ? root.surfaceHover : "transparent"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        spacing: 7

                                        Kirigami.Icon {
                                            Layout.preferredWidth: 14
                                            Layout.preferredHeight: 14
                                            source: "text-x-generic-symbolic"
                                            isMask: true
                                            color: launcherWin.activeSection === "docs" ? root.accentColor : root.textSecondary
                                        }

                                        Text {
                                            text: "DOCUMENTS"
                                            color: root.textSecondary
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                            font.letterSpacing: 1.0
                                        }

                                        Rectangle {
                                            radius: 7
                                            color: root.chipBg
                                            border.width: 1
                                            border.color: root.borderSubtle
                                            Layout.preferredHeight: 18
                                            Layout.preferredWidth: docCountLbl.implicitWidth + 10

                                            Text {
                                                id: docCountLbl
                                                anchors.centerIn: parent
                                                text: root.docSearching ? "…" : String(docResultsModel.count)
                                                color: root.docSearching ? root.accentColor : root.textSecondary
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: root.docSearching
                                                ? "Searching ~/Documents, Desktop, Downloads…"
                                                : (launcherWin.explicitDocMode ? "Document content search (Baloo-free)" : "")
                                            color: root.textMuted
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            visible: !launcherWin.explicitDocMode
                                            text: launcherWin.docsExpanded ? "\u25be" : "\u25b8"
                                            color: root.textSecondary
                                            font.pixelSize: 11
                                        }
                                    }

                                    MouseArea {
                                        id: docHdrArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: launcherWin.explicitDocMode ? Qt.ArrowCursor : Qt.PointingHandCursor
                                        onClicked: {
                                            if (!launcherWin.explicitDocMode) {
                                                root.docSectionCollapsed = !root.docSectionCollapsed;
                                                launcherWin.focusSearch();
                                            }
                                        }
                                    }
                                }

                                ListView {
                                    id: docList
                                    Layout.fillWidth: true
                                    Layout.fillHeight: launcherWin.explicitDocMode && count > 0
                                    Layout.preferredHeight: launcherWin.docListHeight
                                    visible: launcherWin.showDocsSection && launcherWin.docsExpanded && count > 0
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds
                                    spacing: 4
                                    model: docResultsModel

                                    QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                                        policy: QQC2.ScrollBar.AsNeeded
                                        width: 4
                                        contentItem: Rectangle {
                                            implicitWidth: 4
                                            radius: 2
                                            color: root.borderSubtle
                                        }
                                        background: Item {}
                                    }

                                    delegate: Rectangle {
                                        id: docRow
                                        required property int index
                                        required property string title
                                        required property string filePath
                                        required property string shortPath
                                        required property string snippet
                                        required property string matchType

                                        readonly property bool isCur: launcherWin.activeSection === "docs" && docList.currentIndex === index
                                        readonly property string typeBadge: matchType === "pdf" ? "PDF" : (matchType === "doc" ? "DOC" : "TXT")
                                        readonly property string typeIcon: matchType === "pdf"
                                            ? "application-pdf"
                                            : (matchType === "doc" ? "x-office-document" : "text-x-generic")

                                        width: docList.width
                                        height: 50
                                        radius: 14
                                        color: isCur
                                            ? Qt.alpha(root.accentColor, 0.16)
                                            : (docArea.containsMouse ? root.surfaceHover : "transparent")
                                        border.width: 1
                                        border.color: isCur
                                            ? Qt.alpha(root.accentColor, 0.50)
                                            : "transparent"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 12

                                            Kirigami.Icon {
                                                Layout.preferredWidth: 26
                                                Layout.preferredHeight: 26
                                                source: docRow.typeIcon
                                                smooth: true
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: docRow.title
                                                    color: root.textPrimary
                                                    font.pixelSize: 13
                                                    font.weight: docRow.isCur ? Font.DemiBold : Font.Medium
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: docRow.snippet.length > 0
                                                        ? (docRow.shortPath + "  ·  " + docRow.snippet)
                                                        : docRow.shortPath
                                                    color: root.textSecondary
                                                    font.pixelSize: 11
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            Rectangle {
                                                radius: 8
                                                color: root.chipBg
                                                border.width: 1
                                                border.color: root.borderSubtle
                                                Layout.preferredHeight: 22
                                                Layout.preferredWidth: docBadgeLbl.implicitWidth + 12

                                                Text {
                                                    id: docBadgeLbl
                                                    anchors.centerIn: parent
                                                    text: docRow.typeBadge
                                                    color: docRow.matchType === "pdf"
                                                        ? "#F38BA8"
                                                        : (docRow.matchType === "doc" ? root.secondaryAccent : root.textSecondary)
                                                    font.pixelSize: 10
                                                    font.weight: Font.DemiBold
                                                }
                                            }

                                            Text {
                                                visible: docRow.isCur
                                                text: "\u21b5"
                                                color: root.accentColor
                                                font.pixelSize: 13
                                                font.weight: Font.Bold
                                            }
                                        }

                                        MouseArea {
                                            id: docArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: {
                                                launcherWin.activeSection = "docs";
                                                docList.currentIndex = docRow.index;
                                            }
                                            onClicked: root.openDocumentPath(docRow.filePath)
                                        }
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 12
                                    Layout.bottomMargin: 12
                                    visible: launcherWin.explicitDocMode && launcherWin.docsExpanded && docList.count === 0
                                    text: {
                                        const dq = root.extractDocQuery(root.searchQuery);
                                        if (dq.length < 2) return "Type at least 2 characters after 'doc ' to search file contents";
                                        if (root.docSearching) return "Searching documents…";
                                        return "No matching document contents found";
                                    }
                                    color: root.textSecondary
                                    font.pixelSize: 12
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 1
                                    color: root.borderSubtle
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 26

                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            if (launcherWin.explicitDocMode) {
                                                return docResultsModel.count + " document match(es) · Enter to open with xdg-open";
                                            }
                                            const base = launcherWin.hasRunnerResults
                                                ? (root.runnerMatches.count + " result(s)")
                                                : (displayModel.count + " app match(es)");
                                            return launcherWin.showDocsSection && docResultsModel.count > 0
                                                ? (base + "  ·  " + docResultsModel.count + " document(s)")
                                                : base;
                                        }
                                        color: root.textMuted
                                        font.pixelSize: 11
                                    }

                                    Text {
                                        text: "Browse all apps in Grid →"
                                        color: browseArea.containsMouse ? root.accentColor : root.textSecondary
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold

                                        MouseArea {
                                            id: browseArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                searchField.text = "";
                                                root.searchQuery = "";
                                                launcherWin.expandedToGrid = true;
                                                launcherWin.focusSearch();
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // 2. Horizontal Category Pill Tabs (8 LunariaOS buckets + gliding active pill)
                        Rectangle {
                            id: tabBarWrap
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            radius: 19
                            visible: launcherWin.expandedToGrid
                            color: root.surfaceElevated
                            border.width: 1
                            border.color: root.borderSubtle
                            opacity: launcherWin.hasQuery ? 0.55 : 1.0

                            // Shared sliding & stretching active pill (zero shaders)
                            Rectangle {
                                id: tabGlidePill
                                property Item targetItem: {
                                    if (root.searchQuery.trim().length > 0) return null;
                                    for (let i = 0; i < tabRepeater.count; i++) {
                                        const it = tabRepeater.itemAt(i);
                                        if (it && it.isActive) return it;
                                    }
                                    return null;
                                }
                                visible: targetItem !== null
                                x: targetItem ? (tabRow.x + targetItem.x) : 4
                                y: 4
                                width: targetItem ? targetItem.width : 0
                                height: tabBarWrap.height - 8
                                radius: 15
                                color: root.accentColor
                                border.width: 0

                                Behavior on x { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                                Behavior on width { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                            }

                            RowLayout {
                                id: tabRow
                                anchors.fill: parent
                                anchors.margins: 4
                                spacing: 3

                                Repeater {
                                    id: tabRepeater
                                    model: root.categoryTabs

                                    delegate: Rectangle {
                                        id: tabPill
                                        required property var modelData
                                        readonly property bool isActive: root.searchQuery.trim().length === 0 && root.activeTab === modelData.id

                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.minimumWidth: tabLbl.implicitWidth + 14
                                        radius: 15
                                        color: (!isActive && tabArea.containsMouse) ? root.surfaceHover : "transparent"
                                        border.width: 0

                                        Behavior on color {
                                            ColorAnimation { duration: 110 }
                                        }

                                        Text {
                                            id: tabLbl
                                            anchors.centerIn: parent
                                            text: tabPill.modelData.label
                                            color: tabPill.isActive ? root.onAccentColor : (tabArea.containsMouse ? root.textPrimary : root.textSecondary)
                                            font.pixelSize: 12
                                            font.weight: tabPill.isActive ? Font.DemiBold : Font.Medium
                                        }

                                        MouseArea {
                                            id: tabArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (searchField.text.length > 0) {
                                                    searchField.text = "";
                                                    root.searchQuery = "";
                                                }
                                                root.selectTab(tabPill.modelData.id);
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // 3. Clean Icon Grid
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: launcherWin.expandedToGrid

                            GridView {
                                id: appGrid
                                anchors.fill: parent
                                anchors.rightMargin: 6
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                cacheBuffer: 240

                                readonly property int columns: 6
                                cellWidth: Math.floor(width / columns)
                                cellHeight: 106

                                model: displayModel

                                QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                                    policy: QQC2.ScrollBar.AsNeeded
                                    width: 5
                                    contentItem: Rectangle {
                                        implicitWidth: 5
                                        radius: 3
                                        color: parent.pressed ? Qt.alpha(root.accentColor, 0.65) : root.borderSubtle
                                    }
                                    background: Item {}
                                }

                                delegate: Item {
                                    id: appCell
                                    required property int index
                                    required property var model

                                    width: appGrid.cellWidth
                                    height: appGrid.cellHeight

                                    readonly property string appKey: String(model.appKey || "")
                                    readonly property string appName: String(model.name || "")
                                    readonly property var entryObj: {
                                        const eIdx = model.entryIndex;
                                        if (eIdx !== undefined && eIdx >= 0 && eIdx < root.activeEntries.length) {
                                            return root.activeEntries[eIdx];
                                        }
                                        return null;
                                    }
                                    readonly property var appIcon: (entryObj && entryObj.icon) ? entryObj.icon : "application-x-executable"
                                    readonly property bool isCurrent: appGrid.currentIndex === index
                                    readonly property bool isPinned: {
                                        const _v = root.favVersion;
                                        return root.isFavoriteKey(appKey);
                                    }
                                    readonly property bool isHovered: cellArea.containsMouse || starArea.containsMouse

                                    Rectangle {
                                        id: tileBg
                                        anchors.fill: parent
                                        anchors.margins: 5
                                        radius: 16
                                        color: (appCell.isHovered || appCell.isCurrent)
                                            ? Qt.alpha(root.accentColor, cellArea.pressed ? 0.24 : 0.14)
                                            : "transparent"
                                        border.width: 1
                                        border.color: (appCell.isHovered || appCell.isCurrent)
                                            ? Qt.alpha(root.accentColor, 0.48)
                                            : "transparent"

                                        Behavior on color {
                                            ColorAnimation { duration: 100 }
                                        }

                                        Column {
                                            anchors.centerIn: parent
                                            width: parent.width - 14
                                            spacing: 8

                                            Kirigami.Icon {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: 44
                                                height: 44
                                                source: appCell.appIcon
                                                smooth: true
                                                scale: cellArea.pressed ? 0.90 : (appCell.isHovered ? 1.07 : 1.0)
                                                Behavior on scale {
                                                    NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                                                }
                                            }

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: parent.width
                                                text: appCell.appName
                                                color: (appCell.isHovered || appCell.isCurrent) ? root.textPrimary : Qt.alpha(root.textPrimary, 0.88)
                                                font.pixelSize: 12
                                                font.weight: (appCell.isHovered || appCell.isCurrent) ? Font.DemiBold : Font.Normal
                                                horizontalAlignment: Text.AlignHCenter
                                                elide: Text.ElideRight
                                                wrapMode: Text.Wrap
                                                maximumLineCount: 2
                                                lineHeight: 1.15
                                            }
                                        }

                                        MouseArea {
                                            id: cellArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            cursorShape: Qt.PointingHandCursor

                                            onEntered: appGrid.currentIndex = appCell.index
                                            onClicked: function(mouse) {
                                                if (mouse.button === Qt.RightButton) {
                                                    const pt = cellArea.mapToItem(card, mouse.x, mouse.y);
                                                    ctxMenu.targetKey = appCell.appKey;
                                                    ctxMenu.targetName = appCell.appName;
                                                    ctxMenu.targetEntry = appCell.entryObj;
                                                    ctxMenu.targetPinned = root.isFavoriteKey(appCell.appKey);
                                                    const maxX = Math.max(12, card.width - ctxMenu.width - 12);
                                                    const maxY = Math.max(12, card.height - ctxMenu.height - 12);
                                                    ctxMenu.x = Math.min(maxX, Math.max(12, pt.x));
                                                    ctxMenu.y = Math.min(maxY, Math.max(12, pt.y));
                                                    ctxMenu.visible = true;
                                                } else {
                                                    if (ctxMenu.visible) {
                                                        ctxMenu.visible = false;
                                                    } else {
                                                        root.launchEntry(appCell.entryObj);
                                                    }
                                                }
                                            }
                                        }

                                        // 1-click Pin/Unpin Star button with liquid bottom-to-top fill
                                        Rectangle {
                                            id: starBtn
                                            z: 5
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.margins: 6
                                            width: 24
                                            height: 24
                                            radius: 12
                                            clip: true
                                            visible: appCell.isPinned || appCell.isHovered
                                            color: appCell.isHovered ? Qt.alpha(root.surfaceElevated, 0.92) : "transparent"
                                            border.width: (appCell.isHovered || starArea.containsMouse) ? 1 : 0
                                            border.color: starArea.containsMouse
                                                ? Qt.alpha(root.accentColor, 0.72)
                                                : root.borderSubtle
                                            scale: starArea.pressed ? 0.86 : 1.0

                                            Behavior on scale {
                                                NumberAnimation { duration: 160; easing.type: Easing.OutBack }
                                            }

                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                height: appCell.isPinned ? parent.height : 0
                                                radius: 12
                                                color: Qt.alpha(root.accentColor, 0.28)
                                                Behavior on height {
                                                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                                                }
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                text: appCell.isPinned ? "\u2605" : "\u2606"
                                                font.pixelSize: 13
                                                color: appCell.isPinned
                                                    ? root.accentColor
                                                    : (starArea.containsMouse ? root.textPrimary : root.textSecondary)
                                            }

                                            MouseArea {
                                                id: starArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                acceptedButtons: Qt.LeftButton
                                                preventStealing: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: function(mouse) {
                                                    mouse.accepted = true;
                                                    ctxMenu.visible = false;
                                                    pinPopAnim.restart();
                                                    root.toggleFavoriteKey(appCell.appKey);
                                                }
                                            }

                                            SequentialAnimation {
                                                id: pinPopAnim
                                                NumberAnimation { target: starBtn; property: "scale"; to: 1.22; duration: 90; easing.type: Easing.OutCubic }
                                                NumberAnimation { target: starBtn; property: "scale"; to: 1.0; duration: 170; easing.type: Easing.OutBack }
                                            }
                                        }
                                    }
                                }
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: 8
                                visible: appGrid.count === 0 && !(launcherWin.hasQuery && launcherWin.hasRunnerResults)

                                Kirigami.Icon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 32
                                    height: 32
                                    source: root.searchQuery.trim().length > 0 ? "edit-find-symbolic" : "starred-symbolic"
                                    color: root.textMuted
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: root.searchQuery.trim().length > 0
                                        ? "No matching apps"
                                        : (root.activeTab === "favorites"
                                            ? "No favorites pinned yet — hover any app and click \u2606 or right-click"
                                            : "No apps in this category")
                                    color: root.textSecondary
                                    font.pixelSize: 13
                                }
                            }

                            // Inline KRunner fallback inside Grid mode (e.g. typing 12*45 while Grid is open)
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 6
                                visible: appGrid.count === 0 && launcherWin.hasQuery && launcherWin.hasRunnerResults

                                Text {
                                    text: "KRUNNER MATCHES"
                                    color: root.textMuted
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1
                                }

                                ListView {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    clip: true
                                    spacing: 4
                                    model: (appGrid.count === 0 && launcherWin.hasQuery && launcherWin.hasRunnerResults) ? root.runnerMatches : null

                                    delegate: Rectangle {
                                        id: inlineRow
                                        required property int index
                                        required property var model
                                        width: parent ? parent.width : 0
                                        height: 50
                                        radius: 14
                                        color: (index === 0 || inlArea.containsMouse) ? Qt.alpha(root.accentColor, 0.14) : root.surfaceElevated
                                        border.width: 1
                                        border.color: (index === 0 || inlArea.containsMouse) ? Qt.alpha(root.accentColor, 0.45) : root.borderSubtle

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 14
                                            anchors.rightMargin: 14
                                            spacing: 12

                                            Kirigami.Icon {
                                                Layout.preferredWidth: 28
                                                Layout.preferredHeight: 28
                                                source: (inlineRow.model.decoration !== undefined && inlineRow.model.decoration !== null) ? inlineRow.model.decoration : "accessories-calculator"
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: String(inlineRow.model.display || "")
                                                    color: root.textPrimary
                                                    font.pixelSize: 14
                                                    font.weight: Font.DemiBold
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    visible: String(inlineRow.model.subtext || "").length > 0
                                                    text: String(inlineRow.model.subtext || "")
                                                    color: root.textSecondary
                                                    font.pixelSize: 11
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            Text {
                                                visible: inlineRow.index === 0
                                                text: "\u21b5"
                                                color: root.accentColor
                                                font.pixelSize: 14
                                                font.weight: Font.Bold
                                            }
                                        }

                                        MouseArea {
                                            id: inlArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.launchRunnerMatch(inlineRow.index)
                                        }
                                    }
                                }
                            }
                        }

                        // 4. Compact Bottom Footer
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            visible: launcherWin.expandedToGrid
                            color: root.borderSubtle
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            visible: launcherWin.expandedToGrid
                            spacing: 10

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    if (appGrid.currentIndex >= 0 && appGrid.currentIndex < root.activeEntries.length) {
                                        const e = root.activeEntries[appGrid.currentIndex];
                                        if (e && e.description && e.description.length > 0 && e.description !== e.name) {
                                            return e.name + "  —  " + e.description;
                                        }
                                    }
                                    return appGrid.count + (appGrid.count === 1 ? " app" : " apps")
                                         + "  ·  Enter to launch  ·  Click \u2606 or right-click to pin";
                                }
                                color: root.textMuted
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            RowLayout {
                                spacing: 8

                                component PowerCircleBtn : Rectangle {
                                    id: pBtn
                                    property string iconName: ""
                                    property string tipText: ""
                                    property bool isDanger: false
                                    signal triggered()

                                    Layout.preferredWidth: 34
                                    Layout.preferredHeight: 34
                                    radius: 17
                                    color: btnArea.containsMouse
                                        ? (pBtn.isDanger ? Qt.rgba(248 / 255, 81 / 255, 73 / 255, 0.22) : Qt.alpha(root.accentColor, 0.18))
                                        : root.surfaceElevated
                                    border.width: 1
                                    border.color: btnArea.containsMouse
                                        ? (pBtn.isDanger ? Qt.rgba(248 / 255, 81 / 255, 73 / 255, 0.65) : Qt.alpha(root.accentColor, 0.55))
                                        : root.borderSubtle

                                    Behavior on color {
                                        ColorAnimation { duration: 110 }
                                    }

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        width: 16
                                        height: 16
                                        source: pBtn.iconName
                                        color: btnArea.containsMouse
                                            ? (pBtn.isDanger ? "#FF7B72" : root.textPrimary)
                                            : root.textSecondary
                                    }

                                    MouseArea {
                                        id: btnArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pBtn.triggered()
                                    }

                                    QQC2.ToolTip.visible: btnArea.containsMouse
                                    QQC2.ToolTip.delay: 300
                                    QQC2.ToolTip.text: pBtn.tipText
                                }

                                PowerCircleBtn {
                                    iconName: "system-lock-screen-symbolic"
                                    tipText: "Lock"
                                    onTriggered: {
                                        launcherWin.visible = false;
                                        session.lock();
                                    }
                                }

                                PowerCircleBtn {
                                    iconName: "system-log-out-symbolic"
                                    tipText: "Log Out"
                                    onTriggered: {
                                        launcherWin.visible = false;
                                        session.requestLogout();
                                    }
                                }

                                PowerCircleBtn {
                                    iconName: "system-reboot-symbolic"
                                    tipText: "Restart"
                                    onTriggered: {
                                        launcherWin.visible = false;
                                        session.requestReboot();
                                    }
                                }

                                PowerCircleBtn {
                                    iconName: "system-shutdown-symbolic"
                                    tipText: "Shut Down"
                                    isDanger: true
                                    onTriggered: {
                                        launcherWin.visible = false;
                                        session.requestShutdown();
                                    }
                                }
                            }
                        }
                    }

                    // Click-outside dismissal layer for context menu
                    MouseArea {
                        id: ctxDismissLayer
                        z: 49
                        anchors.fill: parent
                        visible: ctxMenu.visible
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: function(mouse) {
                            ctxMenu.visible = false;
                            mouse.accepted = true;
                        }
                    }

                    // Obsidian Right-Click Context Menu
                    Rectangle {
                        id: ctxMenu
                        z: 50
                        visible: false
                        width: 210
                        height: ctxCol.implicitHeight + 12
                        radius: 14
                        color: Qt.alpha(root.surfaceElevated, 0.99)
                        border.width: 1
                        border.color: root.borderSubtle

                        property string targetKey: ""
                        property string targetName: ""
                        property var targetEntry: null
                        property bool targetPinned: false

                        ColumnLayout {
                            id: ctxCol
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                Layout.leftMargin: 10
                                Layout.rightMargin: 10
                                Layout.topMargin: 4
                                Layout.bottomMargin: 2
                                text: ctxMenu.targetName
                                color: root.textSecondary
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 1
                                Layout.leftMargin: 6
                                Layout.rightMargin: 6
                                color: root.borderSubtle
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: 9
                                color: launchItemArea.containsMouse ? Qt.alpha(root.accentColor, 0.16) : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Kirigami.Icon {
                                        Layout.preferredWidth: 16
                                        Layout.preferredHeight: 16
                                        source: "media-playback-start-symbolic"
                                        color: root.textPrimary
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "Launch"
                                        color: root.textPrimary
                                        font.pixelSize: 13
                                    }
                                }

                                MouseArea {
                                    id: launchItemArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const e = ctxMenu.targetEntry;
                                        ctxMenu.visible = false;
                                        root.launchEntry(e);
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: 9
                                color: pinItemArea.containsMouse ? Qt.alpha(root.accentColor, 0.16) : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Text {
                                        Layout.preferredWidth: 16
                                        horizontalAlignment: Text.AlignHCenter
                                        text: ctxMenu.targetPinned ? "\u2605" : "\u2606"
                                        font.pixelSize: 14
                                        color: ctxMenu.targetPinned ? root.accentColor : root.textPrimary
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: ctxMenu.targetPinned ? "Unpin from Favorites" : "Pin to Favorites"
                                        color: root.textPrimary
                                        font.pixelSize: 13
                                    }
                                }

                                MouseArea {
                                    id: pinItemArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const k = ctxMenu.targetKey;
                                        ctxMenu.visible = false;
                                        root.toggleFavoriteKey(k);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
