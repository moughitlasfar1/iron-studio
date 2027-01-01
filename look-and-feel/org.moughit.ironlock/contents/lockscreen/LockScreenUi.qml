/*
    SPDX-FileCopyrightText: 2014 Aleix Pol Gonzalez <aleixpol@blue-systems.com>
    SPDX-FileCopyrightText: 2026 Moughit (Iron Lock — blur-free LunariaOS layouts)
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQml
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.accessibility
import org.kde.plasma.workspace.components as PW
import org.kde.plasma.workspace.keyboardlayout as Keyboards
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker
import org.kde.ki18n
import org.kde.plasma.private.sessions
import org.kde.breeze.components

import "LockConfig.js" as LockConfig

Item {
    id: lockScreenUi

    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    property bool expectingPrompt: false
    property bool showPrompt: false
    property string pendingPassword

    // Iron Lock configuration (safe defaults built-in, never risks lockout)
    property string cfgPreset: "classic"
    property string cfgFontFamily: "Inter"
    property string cfgClockWeight: "Bold"
    property int cfgClockScale: 100
    property int cfgScrimOpacity: 38
    property bool cfgGreetingEnabled: true
    property color cfgAccentColor: "#57e389"

    readonly property int resolvedClockWeight: {
        const w = String(cfgClockWeight || "Bold");
        if (w === "Regular") return Font.Normal;
        if (w === "Medium") return Font.Medium;
        if (w === "SemiBold") return Font.DemiBold;
        if (w === "ExtraBold") return Font.ExtraBold;
        return Font.Bold;
    }

    readonly property real scaleFactor: Math.max(0.7, Math.min(1.4, cfgClockScale / 100.0))
    readonly property real scrimAlpha: Math.max(0.0, Math.min(0.85, cfgScrimOpacity / 100.0))
    readonly property bool isInverted: cfgPreset === "inverted"
    readonly property bool isStacked: cfgPreset === "stacked"
    readonly property bool isText: cfgPreset === "text"
    readonly property bool isOne: cfgPreset === "one"
    readonly property bool isPylonRounded: cfgPreset === "pylon-rounded"
    readonly property bool isPylonEditorial: cfgPreset === "pylon-editorial"
    readonly property bool isClassic: !isInverted && !isStacked && !isText && !isOne && !isPylonRounded && !isPylonEditorial

    property date currentTime: new Date()

    function applyConfigObject(obj) {
        if (!obj || typeof obj !== "object") {
            return;
        }
        const validPresets = ["classic", "inverted", "stacked", "text", "one", "pylon-rounded", "pylon-editorial"];
        const p = String(obj.preset || "classic").toLowerCase();
        cfgPreset = validPresets.indexOf(p) >= 0 ? p : "classic";

        const ff = String(obj.fontFamily || "Inter").trim();
        cfgFontFamily = ff.length > 0 ? ff : "Inter";

        const validWeights = ["Regular", "Medium", "SemiBold", "Bold", "ExtraBold"];
        const cw = String(obj.clockWeight || "Bold");
        cfgClockWeight = validWeights.indexOf(cw) >= 0 ? cw : "Bold";

        const cs = Number(obj.clockScale);
        if (!isNaN(cs) && cs >= 70 && cs <= 140) {
            cfgClockScale = Math.round(cs);
        }

        const so = Number(obj.scrimOpacity);
        if (!isNaN(so) && so >= 0 && so <= 85) {
            cfgScrimOpacity = Math.round(so);
        }

        if (obj.greetingEnabled !== undefined) {
            cfgGreetingEnabled = Boolean(obj.greetingEnabled);
        }

        const ac = String(obj.accentColor || "").trim();
        if (/^#[0-9a-fA-F]{6}$/.test(ac)) {
            cfgAccentColor = ac;
        }
    }

    function greetingText() {
        const h = lockScreenUi.currentTime.getHours();
        let part = "Good evening";
        if (h >= 5 && h < 12) {
            part = "Good morning";
        } else if (h >= 12 && h < 18) {
            part = "Good afternoon";
        }
        const rawUser = (typeof kscreenlocker_userName !== "undefined" && kscreenlocker_userName)
            ? String(kscreenlocker_userName)
            : "Moughit";
        const displayUser = rawUser.charAt(0).toUpperCase() + rawUser.slice(1);
        return part + ", " + displayUser;
    }

    function handleMessage(msg) {
        if (!msg) {
            return;
        }
        if (!root.notification) {
            root.notification += msg;
        } else if (root.notification.includes(msg)) {
            root.notificationRepeated();
        } else {
            root.notification += "\n" + msg;
        }
        lockScreenRoot.uiVisible = true;
    }

    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary

    Component.onCompleted: {
        applyConfigObject(LockConfig.defaults);
    }

    Timer {
        interval: 15000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: lockScreenUi.currentTime = new Date()
    }

    Connections {
        target: authenticator
        ignoreUnknownSignals: true
        function onFailed(kind) {
            if (kind != 0) {
                return;
            }
            const msg = i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Unlocking failed");
            lockScreenUi.handleMessage(msg);
            root.clearPassword();
            authenticator.startAuthenticating();
            notificationRemoveTimer.restart();
            rejectPasswordAnimation.start();
        }

        function onSucceeded() {
            authenticator.stopAuthenticating();
            if (!lockScreenUi.expectingPrompt || authenticator.hadPrompt) {
                Qt.quit();
            } else {
                mainStack.replace(
                    null,
                    Qt.resolvedUrl("NoPasswordUnlock.qml"),
                    { userListModel: users },
                    StackView.Immediate
                );
                mainStack.forceActiveFocus();
            }
        }

        function onInfoMessageChanged() {
            lockScreenUi.handleMessage(authenticator.infoMessage);
        }
        function onErrorMessageChanged() {
            lockScreenUi.handleMessage(authenticator.errorMessage);
        }
        function onPromptChanged() {
            lockScreenUi.handleMessage(authenticator.prompt);
        }
        function onPromptForSecretChanged() {
            mainBlock.showPassword = false;
            mainBlock.mainPasswordBox.forceActiveFocus();
            if (lockScreenUi.showPrompt) {
                lockScreenUi.handleMessage(authenticator.promptForSecret);
            }
        }
        function onPamTimeoutChanged() {
            if (!authenticator.pamTimeout && lockScreenUi.pendingPassword.length > 0) {
                authenticator.respond(lockScreenUi.pendingPassword);
                lockScreenUi.pendingPassword = "";
                mainBlock.enabled = true;
            }
        }
    }

    SessionManagement {
        id: sessionManagement
    }

    AccessibilityStatus {
        id: accessibilityStatus
    }

    KeyboardIndicator.KeyState {
        id: capsLockState
        key: Qt.Key_CapsLock
    }

    Connections {
        target: sessionManagement
        function onAboutToSuspend() {
            root.clearPassword();
        }
    }

    RejectPasswordAnimation {
        id: rejectPasswordAnimation
        target: mainBlock
    }

    MouseArea {
        id: lockScreenRoot

        property bool uiVisible: true
        property bool seenPositionChange: false
        property bool blockUI: containsMouse && (mainStack.depth > 1 || mainBlock.mainPasswordBox.text.length > 0 || Keyboards.KWinVirtualKeyboard.visible)

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: uiVisible ? Qt.ArrowCursor : Qt.BlankCursor
        drag.filterChildren: true
        onPressed: uiVisible = true
        onPositionChanged: {
            if (seenPositionChange) {
                uiVisible = true;
            }
            seenPositionChange = true;
        }
        onUiVisibleChanged: {
            if (uiVisible && Window.window) {
                Window.window.requestActivate();
            }
            if (blockUI) {
                fadeoutTimer.running = false;
            } else if (uiVisible) {
                fadeoutTimer.restart();
            }
            if (uiVisible) {
                authenticator.startAuthenticating();
            } else {
                authenticator.stopAuthenticating();
            }
        }

        Timer {
            interval: 1000
            running: !authenticator.unlocked && parent.uiVisible
            repeat: true
            onTriggered: authenticator.startAuthenticating()
        }

        onBlockUIChanged: {
            if (blockUI) {
                fadeoutTimer.running = false;
                uiVisible = true;
            } else {
                fadeoutTimer.restart();
            }
        }

        ScreenLocker.ActiveScreenMonitor {
            id: activeScreenMonitor
            lockscreenState: ScreenLocker.LockscreenState
            window: lockScreenRoot.Window.window
            onActiveChanged: {
                if (!active) {
                    lockScreenRoot.uiVisible = false;
                }
            }
        }

        Keys.onEscapePressed: {
            if (uiVisible) {
                uiVisible = false;
                if (Keyboards.KWinVirtualKeyboard.visible) {
                    Keyboards.KWinVirtualKeyboard.active = false;
                }
                root.clearPassword();
            }
        }
        Keys.onPressed: event => {
            uiVisible = true;
            event.accepted = false;
        }

        Timer {
            id: fadeoutTimer
            interval: 10000
            running: true
            onTriggered: {
                if (!lockScreenRoot.blockUI) {
                    mainBlock.mainPasswordBox.showPassword = false;
                    lockScreenRoot.uiVisible = false;
                }
            }
        }

        Timer {
            id: notificationRemoveTimer
            interval: 3000
            onTriggered: root.notification = ""
        }

        PropertyAnimation {
            id: launchAnimation
            target: lockScreenRoot
            property: "opacity"
            from: 0
            to: 1
            duration: 240
        }

        Component.onCompleted: {
            launchAnimation.start();
            authenticator.startAuthenticating();
        }

        // Blur-free dark scrim over the real kscreenlockerrc wallpaper (zero shaders!)
        Rectangle {
            id: flatScrim
            anchors.fill: parent
            color: Qt.rgba(
                8 / 255,
                10 / 255,
                15 / 255,
                lockScreenRoot.uiVisible
                    ? Math.min(0.88, lockScreenUi.scrimAlpha + 0.16)
                    : lockScreenUi.scrimAlpha
            )
            Behavior on color {
                ColorAnimation { duration: 240; easing.type: Easing.OutCubic }
            }
        }

        // Pure QML vertical contrast gradient (zero shader overhead on nouveau)
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(5 / 255, 7 / 255, 11 / 255, 0.34) }
                GradientStop { position: 0.5; color: Qt.rgba(5 / 255, 7 / 255, 11 / 255, 0.06) }
                GradientStop { position: 1.0; color: Qt.rgba(5 / 255, 7 / 255, 11 / 255, 0.52) }
            }
        }

        // ==================== CLOCK / DATE / GREETING (5 LunariaOS Presets) ====================
        Item {
            id: clockStage
            anchors.fill: parent
            visible: config.alwaysShowClock && !(config.hideClockWhenIdle && !lockScreenRoot.uiVisible)

            // 1. CLASSIC & 5. ONE
            Column {
                visible: lockScreenUi.isClassic || lockScreenUi.isOne
                anchors.horizontalCenter: parent.horizontalCenter
                y: lockScreenUi.isOne
                    ? Math.round(parent.height * 0.13)
                    : (lockScreenRoot.uiVisible ? Math.round(parent.height * 0.12) : Math.round(parent.height * 0.31))
                spacing: lockScreenUi.isOne ? 8 : 6

                Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: lockScreenUi.isOne ? 16 : 0

                    Text {
                        text: Qt.formatTime(lockScreenUi.currentTime, "HH:mm")
                        color: "#F4F7FF"
                        font.family: lockScreenUi.cfgFontFamily
                        font.pixelSize: Math.round((lockScreenUi.isOne ? 92 : 76) * lockScreenUi.scaleFactor)
                        font.weight: lockScreenUi.resolvedClockWeight
                        font.letterSpacing: Math.round((lockScreenUi.isOne ? -2.3 : -1.9) * lockScreenUi.scaleFactor)
                        font.features: ({ "tnum": 1 })
                        renderType: Text.NativeRendering
                    }

                    Text {
                        visible: lockScreenUi.isOne
                        anchors.verticalCenter: parent.verticalCenter
                        text: "·  " + Qt.formatDate(lockScreenUi.currentTime, "ddd d MMM").toUpperCase()
                        color: lockScreenUi.cfgAccentColor
                        font.family: lockScreenUi.cfgFontFamily
                        font.pixelSize: Math.round(18 * lockScreenUi.scaleFactor)
                        font.weight: Font.DemiBold
                        font.letterSpacing: 2.0
                    }
                }

                Text {
                    visible: lockScreenUi.isClassic
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDate(lockScreenUi.currentTime, "dddd, d MMMM yyyy")
                    color: Qt.rgba(220 / 255, 228 / 255, 245 / 255, 0.88)
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(18 * lockScreenUi.scaleFactor)
                    font.weight: Font.Medium
                }

                Text {
                    visible: lockScreenUi.cfgGreetingEnabled
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: lockScreenUi.greetingText()
                    color: lockScreenUi.isOne
                        ? Qt.rgba(220 / 255, 228 / 255, 245 / 255, 0.80)
                        : lockScreenUi.cfgAccentColor
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(14 * lockScreenUi.scaleFactor)
                    font.weight: Font.Medium
                }
            }

            // 2. INVERTED (Clock anchored in lower zone)
            Column {
                visible: lockScreenUi.isInverted
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Math.round(parent.height * 0.13)
                spacing: 6

                Text {
                    visible: lockScreenUi.cfgGreetingEnabled
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: lockScreenUi.greetingText()
                    color: lockScreenUi.cfgAccentColor
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(14 * lockScreenUi.scaleFactor)
                    font.weight: Font.DemiBold
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(lockScreenUi.currentTime, "HH:mm")
                    color: "#F4F7FF"
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(82 * lockScreenUi.scaleFactor)
                    font.weight: lockScreenUi.resolvedClockWeight
                    font.letterSpacing: Math.round(-2.0 * lockScreenUi.scaleFactor)
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDate(lockScreenUi.currentTime, "dddd · d MMMM")
                    color: Qt.rgba(220 / 255, 228 / 255, 245 / 255, 0.82)
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(16 * lockScreenUi.scaleFactor)
                    font.weight: Font.Medium
                }
            }

            // 3. STACKED (Large vertical two-line HH / mm)
            Column {
                visible: lockScreenUi.isStacked
                anchors.horizontalCenter: parent.horizontalCenter
                y: lockScreenRoot.uiVisible ? Math.round(parent.height * 0.08) : Math.round(parent.height * 0.22)
                spacing: -14 * lockScreenUi.scaleFactor

                Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(lockScreenUi.currentTime, "HH")
                    color: "#F4F7FF"
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(108 * lockScreenUi.scaleFactor)
                    font.weight: lockScreenUi.resolvedClockWeight
                    font.letterSpacing: Math.round(-3.2 * lockScreenUi.scaleFactor)
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(lockScreenUi.currentTime, "mm")
                    color: lockScreenUi.cfgAccentColor
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(108 * lockScreenUi.scaleFactor)
                    font.weight: lockScreenUi.resolvedClockWeight
                    font.letterSpacing: Math.round(-3.2 * lockScreenUi.scaleFactor)
                    font.features: ({ "tnum": 1 })
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: stackDateLbl.implicitWidth + 28
                    height: 30
                    radius: 15
                    color: Qt.rgba(14 / 255, 18 / 255, 26 / 255, 0.82)
                    border.width: 1
                    border.color: Qt.alpha(lockScreenUi.cfgAccentColor, 0.42)

                    Text {
                        id: stackDateLbl
                        anchors.centerIn: parent
                        text: Qt.formatDate(lockScreenUi.currentTime, "ddd, d MMM yyyy").toUpperCase()
                        color: "#EEF2FA"
                        font.family: lockScreenUi.cfgFontFamily
                        font.pixelSize: Math.round(12 * lockScreenUi.scaleFactor)
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.8
                    }
                }

                Item { width: 1; height: 18 }

                Text {
                    visible: lockScreenUi.cfgGreetingEnabled
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: lockScreenUi.greetingText()
                    color: Qt.rgba(220 / 255, 228 / 255, 245 / 255, 0.82)
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(13 * lockScreenUi.scaleFactor)
                    font.weight: Font.Medium
                }
            }

            // 4. TEXT (Minimal editorial typographic layout)
            Column {
                visible: lockScreenUi.isText
                anchors.left: parent.left
                anchors.leftMargin: Math.round(parent.width * 0.08)
                y: Math.round(parent.height * 0.22)
                spacing: 8

                Text {
                    text: Qt.formatDate(lockScreenUi.currentTime, "dddd, d MMMM").toUpperCase()
                    color: lockScreenUi.cfgAccentColor
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(14 * lockScreenUi.scaleFactor)
                    font.weight: Font.Bold
                    font.letterSpacing: 3.2
                }

                Text {
                    text: "It is " + Qt.formatTime(lockScreenUi.currentTime, "HH:mm") + "."
                    color: "#F4F7FF"
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(64 * lockScreenUi.scaleFactor)
                    font.weight: lockScreenUi.resolvedClockWeight
                    font.letterSpacing: Math.round(-1.6 * lockScreenUi.scaleFactor)
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    visible: lockScreenUi.cfgGreetingEnabled
                    text: lockScreenUi.greetingText() + " — type your password to resume."
                    color: Qt.rgba(216 / 255, 224 / 255, 244 / 255, 0.78)
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(15 * lockScreenUi.scaleFactor)
                }
            }

            // 6. PYLON-ROUNDED (Pixel M3 ultra-bold stacked HH / mm)
            Column {
                visible: lockScreenUi.isPylonRounded
                anchors.horizontalCenter: parent.horizontalCenter
                y: lockScreenRoot.uiVisible ? Math.round(parent.height * 0.05) : Math.round(parent.height * 0.16)
                spacing: Math.round(14 * lockScreenUi.scaleFactor)

                Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Math.round(-28 * lockScreenUi.scaleFactor)

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatTime(lockScreenUi.currentTime, "HH")
                        color: "#F4F7FF"
                        font.family: lockScreenUi.cfgFontFamily
                        font.pixelSize: Math.round(140 * lockScreenUi.scaleFactor)
                        font.weight: Font.Black
                        font.letterSpacing: Math.round(-4.2 * lockScreenUi.scaleFactor)
                        font.features: ({ "tnum": 1 })
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatTime(lockScreenUi.currentTime, "mm")
                        color: lockScreenUi.cfgAccentColor
                        font.family: lockScreenUi.cfgFontFamily
                        font.pixelSize: Math.round(140 * lockScreenUi.scaleFactor)
                        font.weight: Font.Black
                        font.letterSpacing: Math.round(-4.2 * lockScreenUi.scaleFactor)
                        font.features: ({ "tnum": 1 })
                    }
                }

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDate(lockScreenUi.currentTime, "ddd, d MMM yyyy").toUpperCase()
                        color: Qt.rgba(236 / 255, 235 / 255, 255 / 255, 0.88)
                        font.family: lockScreenUi.cfgFontFamily
                        font.pixelSize: Math.round(13 * lockScreenUi.scaleFactor)
                        font.weight: Font.DemiBold
                        font.letterSpacing: 2.2
                    }

                    Text {
                        visible: lockScreenUi.cfgGreetingEnabled
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: lockScreenUi.greetingText()
                        color: lockScreenUi.cfgAccentColor
                        font.family: lockScreenUi.cfgFontFamily
                        font.pixelSize: Math.round(13 * lockScreenUi.scaleFactor)
                        font.weight: Font.Medium
                    }
                }
            }

            // 7. PYLON-EDITORIAL (Expressive italic serif stacked HH / mm)
            Column {
                visible: lockScreenUi.isPylonEditorial
                anchors.horizontalCenter: parent.horizontalCenter
                y: lockScreenRoot.uiVisible ? Math.round(parent.height * 0.06) : Math.round(parent.height * 0.17)
                spacing: Math.round(14 * lockScreenUi.scaleFactor)

                Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Math.round(-26 * lockScreenUi.scaleFactor)

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatTime(lockScreenUi.currentTime, "HH")
                        color: lockScreenUi.cfgAccentColor
                        font.family: "Noto Serif"
                        font.italic: true
                        font.pixelSize: Math.round(136 * lockScreenUi.scaleFactor)
                        font.weight: Font.Bold
                        font.letterSpacing: Math.round(-2.5 * lockScreenUi.scaleFactor)
                        font.features: ({ "tnum": 1 })
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatTime(lockScreenUi.currentTime, "mm")
                        color: Qt.lighter(lockScreenUi.cfgAccentColor, 1.18)
                        font.family: "Noto Serif"
                        font.italic: true
                        font.pixelSize: Math.round(136 * lockScreenUi.scaleFactor)
                        font.weight: Font.Bold
                        font.letterSpacing: Math.round(-2.5 * lockScreenUi.scaleFactor)
                        font.features: ({ "tnum": 1 })
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDate(lockScreenUi.currentTime, "dddd, d MMMM").toUpperCase()
                    color: Qt.rgba(236 / 255, 235 / 255, 255 / 255, 0.86)
                    font.family: lockScreenUi.cfgFontFamily
                    font.pixelSize: Math.round(12 * lockScreenUi.scaleFactor)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 3.0
                }
            }
        }

        ListModel {
            id: users
            Component.onCompleted: {
                users.append({
                    name: kscreenlocker_userName,
                    realName: kscreenlocker_userName,
                    icon: kscreenlocker_userImage !== ""
                        ? "file://" + kscreenlocker_userImage.split("/").map(encodeURIComponent).join("/")
                        : ""
                });
            }
        }

        // ==================== AUTH / PASSWORD PROMPT ====================
        StackView {
            id: mainStack
            anchors {
                left: parent.left
                right: parent.right
            }
            y: lockScreenUi.isInverted
                ? Math.round(-parent.height * 0.16)
                : ((lockScreenUi.isPylonRounded || lockScreenUi.isPylonEditorial)
                    ? Math.round(parent.height * 0.21)
                    : (lockScreenUi.isStacked
                        ? Math.round(parent.height * 0.17)
                        : (lockScreenUi.isText
                            ? Math.round(parent.height * 0.14)
                            : Math.round(parent.height * 0.09))))
            height: lockScreenRoot.height
            focus: true
            opacity: lockScreenRoot.uiVisible ? 1 : 0
            visible: opacity > 0

            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            initialItem: MainBlock {
                id: mainBlock
                lockScreenUiVisible: lockScreenRoot.uiVisible
                ironAccent: lockScreenUi.cfgAccentColor
                compactPill: lockScreenUi.isInverted || lockScreenUi.isText || lockScreenUi.isOne || lockScreenUi.isPylonRounded || lockScreenUi.isPylonEditorial
                showUserList: !lockScreenUi.isText && !lockScreenUi.isOne && !lockScreenUi.isPylonRounded && !lockScreenUi.isPylonEditorial

                StackView.onStatusChanged: {
                    if (StackView.status === StackView.Activating) {
                        mainPasswordBox.clear();
                        mainPasswordBox.focus = true;
                        root.notification = "";
                    }
                }
                userListModel: users

                authenticationTypeItem: RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true
                    visible: authenticationTypeRepeater.count > 1

                    Repeater {
                        id: authenticationTypeRepeater
                        model: ScreenLocker.AuthenticatorModel

                        delegate: PlasmaComponents3.Button {
                            required property int type
                            required property string iconName
                            required property bool passwordField
                            required property bool expectingPrompt
                            required property string tooltip
                            required property bool showPrompt
                            required property bool functional

                            onFunctionalChanged: {
                                if (functional) {
                                    return;
                                }
                                root.notification = "";
                                mainBlock.passwordInputVisible = false;
                                lockScreenUi.handleMessage(KI18n.i18ndc(
                                    "plasma_shell_org.kde.plasma.desktop",
                                    "@info:status",
                                    "This authentication method is not functioning correctly. Please try another method, and check your system configuration."
                                ));
                            }

                            enabled: functional
                            icon.name: iconName
                            icon.color: functional ? undefined : Kirigami.Theme.negativeTextColor
                            checked: authenticator.authenticator === type
                            onClicked: {
                                authenticator.authenticator = type;
                                root.notification = "";
                                mainBlock.passwordInputVisible = passwordField;
                                lockScreenUi.expectingPrompt = expectingPrompt;
                                lockScreenUi.showPrompt = showPrompt;
                            }

                            PlasmaComponents3.ToolTip.text: tooltip
                            PlasmaComponents3.ToolTip.delay: Kirigami.Units.toolTipDelay
                            PlasmaComponents3.ToolTip.visible: hovered

                            Component.onCompleted: {
                                if (checked) {
                                    clicked();
                                }
                            }
                        }
                    }
                }

                notificationMessage: {
                    const parts = [];
                    if (capsLockState.locked) {
                        parts.push(i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Caps Lock is on"));
                    }
                    if (accessibilityStatus.slowKeysEnabled) {
                        parts.push(i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Slow Keys are enabled"));
                    }
                    if (root.notification) {
                        parts.push(root.notification);
                    }
                    return parts.join(" • ");
                }

                onPasswordResult: password => {
                    if (authenticator.pamTimeout) {
                        lockScreenUi.pendingPassword = password;
                        mainBlock.enabled = false;
                    } else {
                        authenticator.respond(password);
                    }
                }

                actionItems: [
                    ActionButton {
                        Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
                        text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "Slee&p")
                        icon.name: "system-suspend"
                        onClicked: sessionManagement.suspend()
                        visible: sessionManagement.canSuspend
                    },
                    ActionButton {
                        Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
                        text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "&Hibernate")
                        icon.name: "system-suspend-hibernate"
                        onClicked: sessionManagement.hibernate()
                        visible: sessionManagement.canHibernate
                    },
                    ActionButton {
                        Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
                        text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "Switch &User")
                        icon.name: "system-switch-user"
                        onClicked: sessionManagement.switchUser()
                        visible: sessionManagement.canSwitchUser
                    }
                ]

                Loader {
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    Layout.fillWidth: true
                    Layout.preferredHeight: item ? item.implicitHeight : 0
                    active: config.showMediaControls
                    source: "MediaControls.qml"
                }
            }
        }

        Loader {
            z: 2
            active: root.viewVisible
            source: "LockOsd.qml"
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: Kirigami.Units.gridUnit
            }
        }

        // Footer bar (virtual keyboard, keyboard layout switcher, battery)
        RowLayout {
            id: footer
            opacity: lockScreenRoot.uiVisible ? 1 : 0.72
            Behavior on opacity { NumberAnimation { duration: 180 } }
            anchors {
                bottom: parent.bottom
                left: parent.left
                right: parent.right
                margins: Kirigami.Units.smallSpacing
            }
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents3.ToolButton {
                id: virtualKeyboardButton
                focusPolicy: Qt.TabFocus
                text: i18ndc("plasma_shell_org.kde.plasma.desktop", "Button to show/hide virtual keyboard", "Virtual Keyboard")
                icon.name: Keyboards.KWinVirtualKeyboard.visible ? "input-keyboard-virtual-on" : "input-keyboard-virtual-off"
                onClicked: {
                    if (Keyboards.KWinVirtualKeyboard.visible) {
                        Keyboards.KWinVirtualKeyboard.active = false;
                    } else {
                        mainBlock.mainPasswordBox.forceActiveFocus();
                        Keyboards.KWinVirtualKeyboard.forceActivate();
                    }
                }
                Layout.fillHeight: true
            }

            PlasmaComponents3.ToolButton {
                id: keyboardButton
                focusPolicy: Qt.TabFocus
                Accessible.description: i18ndc("plasma_shell_org.kde.plasma.desktop", "Button to change keyboard layout", "Switch layout")
                icon.name: "input-keyboard"

                PW.KeyboardLayoutSwitcher {
                    id: keyboardLayoutSwitcher
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                }

                text: keyboardLayoutSwitcher.layoutNames.longName
                onClicked: keyboardLayoutSwitcher.keyboardLayout.switchToNextLayout()
                visible: keyboardLayoutSwitcher.hasMultipleKeyboardLayouts
                Layout.fillHeight: true
            }

            Item { Layout.fillWidth: true }

            Battery {}
        }
    }
}
