import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.kirigami as Kirigami
import org.kde.breeze.components

Item {
    id: root
    width: 1600
    height: 900

    readonly property string cfgPreset: String(config.preset || "classic").toLowerCase()
    readonly property string cfgFontFamily: String(config.fontFamily || "Inter")
    readonly property string cfgClockWeight: String(config.clockWeight || "Bold")
    readonly property int cfgClockScale: {
        const v = Number(config.clockScale);
        return (!isNaN(v) && v >= 70 && v <= 140) ? Math.round(v) : 100;
    }
    readonly property int cfgScrimOpacity: {
        const v = Number(config.scrimOpacity);
        return (!isNaN(v) && v >= 0 && v <= 85) ? Math.round(v) : 45;
    }
    readonly property bool cfgGreetingEnabled: String(config.greetingEnabled || "true") !== "false"

    readonly property color cBg: config.bgColor || "#1A120E"
    readonly property color cCard: config.cardColor || "#261B15"
    readonly property color cBorder: config.borderColor || "#3D2B22"
    readonly property color cAccent: config.accentColor || "#E86F2C"
    readonly property color cText: config.textColor || "#F5E6D3"
    readonly property color cMuted: config.mutedColor || "#B8A392"

    readonly property real scaleFactor: cfgClockScale / 100.0
    readonly property real scrimAlpha: cfgScrimOpacity / 100.0
    readonly property bool isInverted: cfgPreset === "inverted"
    readonly property bool isStacked: cfgPreset === "stacked"
    readonly property bool isText: cfgPreset === "text"
    readonly property bool isOne: cfgPreset === "one"
    readonly property bool isPylonRounded: cfgPreset === "pylon-rounded"
    readonly property bool isPylonEditorial: cfgPreset === "pylon-editorial"
    readonly property bool isClassic: !isInverted && !isStacked && !isText && !isOne && !isPylonRounded && !isPylonEditorial

    readonly property int resolvedClockWeight: {
        if (cfgClockWeight === "Regular") return Font.Normal;
        if (cfgClockWeight === "Medium") return Font.Medium;
        if (cfgClockWeight === "SemiBold") return Font.DemiBold;
        if (cfgClockWeight === "ExtraBold") return Font.ExtraBold;
        return Font.Bold;
    }

    property date currentTime: new Date()
    property string notificationMessage: ""
    property int currentUserIdx: userModel.lastIndex >= 0 ? userModel.lastIndex : 0

    readonly property string activeUsername: {
        if (userModel.count > 0) {
            return userNameField.text.length > 0 ? userNameField.text : String(userModel.lastUser || "moughit");
        }
        return userNameField.text || "moughit";
    }

    readonly property string resolvedFontName: interBoldLoader.status === FontLoader.Ready ? interBoldLoader.name : cfgFontFamily
    readonly property string resolvedExtraBoldName: interExtraBoldLoader.status === FontLoader.Ready ? interExtraBoldLoader.name : resolvedFontName

    FontLoader { id: interRegularLoader; source: "fonts/Inter-Regular.ttf" }
    FontLoader { id: interBoldLoader; source: "fonts/Inter-Bold.ttf" }
    FontLoader { id: interExtraBoldLoader; source: "fonts/Inter-ExtraBold.ttf" }

    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary
    Kirigami.Theme.inherit: false

    KeyboardIndicator.KeyState {
        id: capsLockState
        key: Qt.Key_CapsLock
    }

    Timer {
        interval: 15000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.currentTime = new Date()
    }

    function greetingText() {
        const h = root.currentTime.getHours();
        let part = "Good evening";
        if (h >= 5 && h < 12) part = "Good morning";
        else if (h >= 12 && h < 18) part = "Good afternoon";
        const u = root.activeUsername || "moughit";
        return part + ", " + u.charAt(0).toUpperCase() + u.slice(1);
    }

    function doLogin() {
        root.notificationMessage = "";
        sddm.login(root.activeUsername, passwordBox.text, sessionButton.currentIndex);
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.notificationMessage = "Login failed — check password";
            passwordBox.text = "";
            passwordBox.forceActiveFocus();
            shakeAnim.restart();
        }
        function onLoginSucceeded() {
            root.notificationMessage = "";
        }
    }

    // Background image + blur-free flat espresso scrim + pure QML vignette
    Rectangle {
        anchors.fill: parent
        color: root.cBg

        Image {
            anchors.fill: parent
            source: config.background || "bg.jpg"
            fillMode: Image.PreserveAspectCrop
            asynchronous: false
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(root.cBg.r, root.cBg.g, root.cBg.b, Math.min(0.88, root.scrimAlpha + 0.14))
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.06, 0.04, 0.03, 0.36) }
                GradientStop { position: 0.5; color: Qt.rgba(0.06, 0.04, 0.03, 0.08) }
                GradientStop { position: 1.0; color: Qt.rgba(0.05, 0.03, 0.02, 0.56) }
            }
        }
    }

    // ==================== CLOCK / DATE / GREETING (5 Iron Lock Presets) ====================
    Item {
        id: clockStage
        anchors.fill: parent

        // Classic & One
        Column {
            visible: root.isClassic || root.isOne
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.12)
            spacing: root.isOne ? 8 : 6

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.isOne ? 16 : 0

                Text {
                    text: Qt.formatTime(root.currentTime, "HH:mm")
                    color: root.cText
                    font.family: root.resolvedFontName
                    font.pixelSize: Math.round((root.isOne ? 92 : 76) * root.scaleFactor)
                    font.weight: root.resolvedClockWeight
                    font.letterSpacing: Math.round((root.isOne ? -2.3 : -1.9) * root.scaleFactor)
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    visible: root.isOne
                    anchors.verticalCenter: parent.verticalCenter
                    text: "·  " + Qt.formatDate(root.currentTime, "ddd d MMM").toUpperCase()
                    color: root.cAccent
                    font.family: root.resolvedFontName
                    font.pixelSize: Math.round(18 * root.scaleFactor)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 2.0
                }
            }

            Text {
                visible: root.isClassic
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(root.currentTime, "dddd, d MMMM yyyy")
                color: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.88)
                font.family: root.resolvedFontName
                font.pixelSize: Math.round(18 * root.scaleFactor)
                font.weight: Font.Medium
            }

            Text {
                visible: root.cfgGreetingEnabled
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.greetingText()
                color: root.cAccent
                font.family: root.resolvedFontName
                font.pixelSize: Math.round(14 * root.scaleFactor)
                font.weight: Font.Medium
            }
        }

        // Inverted
        Column {
            visible: root.isInverted
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.round(parent.height * 0.14)
            spacing: 6

            Text {
                visible: root.cfgGreetingEnabled
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.greetingText()
                color: root.cAccent
                font.family: root.resolvedFontName
                font.pixelSize: Math.round(14 * root.scaleFactor)
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.currentTime, "HH:mm")
                color: root.cText
                font.family: root.resolvedFontName
                font.pixelSize: Math.round(82 * root.scaleFactor)
                font.weight: root.resolvedClockWeight
                font.letterSpacing: Math.round(-2.0 * root.scaleFactor)
                font.features: ({ "tnum": 1 })
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(root.currentTime, "dddd · d MMMM")
                color: root.cMuted
                font.family: root.resolvedFontName
                font.pixelSize: Math.round(16 * root.scaleFactor)
            }
        }

        // Stacked
        Column {
            visible: root.isStacked
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.08)
            spacing: -14 * root.scaleFactor

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.currentTime, "HH")
                color: root.cText
                font.family: root.resolvedFontName
                font.pixelSize: Math.round(108 * root.scaleFactor)
                font.weight: root.resolvedClockWeight
                font.letterSpacing: Math.round(-3.2 * root.scaleFactor)
                font.features: ({ "tnum": 1 })
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.currentTime, "mm")
                color: root.cAccent
                font.family: root.resolvedFontName
                font.pixelSize: Math.round(108 * root.scaleFactor)
                font.weight: root.resolvedClockWeight
                font.letterSpacing: Math.round(-3.2 * root.scaleFactor)
                font.features: ({ "tnum": 1 })
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: sdLbl.implicitWidth + 28
                height: 30
                radius: 15
                color: Qt.rgba(root.cCard.r, root.cCard.g, root.cCard.b, 0.90)
                border.width: 1
                border.color: root.cBorder
                Text {
                    id: sdLbl
                    anchors.centerIn: parent
                    text: Qt.formatDate(root.currentTime, "ddd, d MMM yyyy").toUpperCase()
                    color: root.cText
                    font.family: root.resolvedFontName
                    font.pixelSize: Math.round(12 * root.scaleFactor)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.8
                }
            }
        }

        // Text
        Column {
            visible: root.isText
            anchors.left: parent.left
            anchors.leftMargin: Math.round(parent.width * 0.08)
            y: Math.round(parent.height * 0.22)
            spacing: 8

            Text {
                text: Qt.formatDate(root.currentTime, "dddd, d MMMM").toUpperCase()
                color: root.cAccent
                font.family: root.resolvedFontName
                font.pixelSize: Math.round(14 * root.scaleFactor)
                font.weight: Font.Bold
                font.letterSpacing: 3.0
            }
            Text {
                text: "It is " + Qt.formatTime(root.currentTime, "HH:mm") + "."
                color: root.cText
                font.family: root.resolvedFontName
                font.pixelSize: Math.round(64 * root.scaleFactor)
                font.weight: root.resolvedClockWeight
                font.letterSpacing: Math.round(-1.6 * root.scaleFactor)
                font.features: ({ "tnum": 1 })
            }
        }

        // Pylon Rounded (Pixel M3 ultra-bold stacked HH / mm)
        Column {
            visible: root.isPylonRounded
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.05)
            spacing: Math.round(-28 * root.scaleFactor)

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.currentTime, "HH")
                color: root.cText
                font.family: root.resolvedExtraBoldName
                font.pixelSize: Math.round(140 * root.scaleFactor)
                font.weight: Font.Black
                font.letterSpacing: Math.round(-4.2 * root.scaleFactor)
                font.features: ({ "tnum": 1 })
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.currentTime, "mm")
                color: root.cAccent
                font.family: root.resolvedExtraBoldName
                font.pixelSize: Math.round(140 * root.scaleFactor)
                font.weight: Font.Black
                font.letterSpacing: Math.round(-4.2 * root.scaleFactor)
                font.features: ({ "tnum": 1 })
            }
            Item { width: 1; height: Math.round(32 * root.scaleFactor) }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(root.currentTime, "ddd, d MMM yyyy").toUpperCase()
                color: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.86)
                font.family: root.resolvedFontName
                font.pixelSize: Math.round(13 * root.scaleFactor)
                font.weight: Font.DemiBold
                font.letterSpacing: 2.2
            }
        }

        // Pylon Editorial (expressive italic serif stacked HH / mm)
        Column {
            visible: root.isPylonEditorial
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.06)
            spacing: Math.round(-26 * root.scaleFactor)

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.currentTime, "HH")
                color: root.cAccent
                font.family: "Noto Serif"
                font.italic: true
                font.pixelSize: Math.round(136 * root.scaleFactor)
                font.weight: Font.Bold
                font.letterSpacing: Math.round(-2.5 * root.scaleFactor)
                font.features: ({ "tnum": 1 })
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.currentTime, "mm")
                color: Qt.lighter(root.cAccent, 1.18)
                font.family: "Noto Serif"
                font.italic: true
                font.pixelSize: Math.round(136 * root.scaleFactor)
                font.weight: Font.Bold
                font.letterSpacing: Math.round(-2.5 * root.scaleFactor)
                font.features: ({ "tnum": 1 })
            }
            Item { width: 1; height: Math.round(30 * root.scaleFactor) }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(root.currentTime, "dddd, d MMMM").toUpperCase()
                color: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.84)
                font.family: root.resolvedFontName
                font.pixelSize: Math.round(12 * root.scaleFactor)
                font.weight: Font.DemiBold
                font.letterSpacing: 3.0
            }
        }
    }

    // ==================== LOGIN CARD (Avatar + Password Pill + Power) ====================
    ColumnLayout {
        id: loginCol
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.isInverted
            ? Math.round(parent.height * 0.26)
            : ((root.isPylonRounded || root.isPylonEditorial)
                ? Math.round(parent.height * 0.62)
                : (root.isStacked
                    ? Math.round(parent.height * 0.54)
                    : Math.round(parent.height * 0.44)))
        width: 340
        spacing: 12

        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: loginCol; property: "anchors.horizontalCenterOffset"; to: -10; duration: 55 }
            NumberAnimation { target: loginCol; property: "anchors.horizontalCenterOffset"; to: 10; duration: 75 }
            NumberAnimation { target: loginCol; property: "anchors.horizontalCenterOffset"; to: -6; duration: 65 }
            NumberAnimation { target: loginCol; property: "anchors.horizontalCenterOffset"; to: 0; duration: 65 }
        }

        // User avatar ring
        Rectangle {
            visible: !root.isText && !root.isOne && !root.isPylonRounded && !root.isPylonEditorial
            Layout.alignment: Qt.AlignHCenter
            width: 84
            height: 84
            radius: 42
            color: root.cCard
            border.width: 2
            border.color: Qt.alpha(root.cAccent, 0.72)

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 44
                height: 44
                source: "user-identity"
                isMask: true
                color: root.cText
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.activeUsername
            color: root.cText
            font.family: root.resolvedFontName
            font.pixelSize: 17
            font.weight: Font.DemiBold
        }

        QQC2.TextField {
            id: userNameField
            visible: false
            text: String(userModel.lastUser || "")
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                radius: 23
                color: Qt.rgba(root.cCard.r, root.cCard.g, root.cCard.b, 0.94)
                border.width: passwordBox.activeFocus ? 1.5 : 1
                border.color: passwordBox.activeFocus ? root.cAccent : root.cBorder

                Behavior on border.color { ColorAnimation { duration: 140 } }

                QQC2.TextField {
                    id: passwordBox
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 14
                    echoMode: TextInput.Password
                    placeholderText: "Password"
                    placeholderTextColor: Qt.rgba(root.cMuted.r, root.cMuted.g, root.cMuted.b, 0.65)
                    color: root.cText
                    font.pixelSize: 14
                    background: Item {}
                    focus: true
                    onAccepted: root.doLogin()
                    Component.onCompleted: Qt.callLater(() => passwordBox.forceActiveFocus())
                }
            }

            Rectangle {
                Layout.preferredWidth: 46
                Layout.preferredHeight: 46
                radius: 23
                color: goMa.containsMouse ? root.cAccent : root.cCard
                border.width: 1
                border.color: root.cAccent

                Behavior on color { ColorAnimation { duration: 120 } }

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: "go-next-symbolic"
                    isMask: true
                    color: goMa.containsMouse ? root.cBg : root.cText
                }

                MouseArea {
                    id: goMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.doLogin()
                }
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: capsLockState.locked || root.notificationMessage.length > 0
            text: {
                const parts = [];
                if (capsLockState.locked) parts.push("Caps Lock is on");
                if (root.notificationMessage.length > 0) parts.push(root.notificationMessage);
                return parts.join(" · ");
            }
            color: root.cAccent
            font.pixelSize: 12
            font.weight: Font.Medium
        }

        // Power action row
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 8
            spacing: 16

            component PwrPill : Column {
                property string iconName: ""
                property string label: ""
                signal triggered()
                spacing: 4
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 40
                    height: 40
                    radius: 20
                    color: pm.containsMouse ? Qt.rgba(root.cAccent.r, root.cAccent.g, root.cAccent.b, 0.22) : Qt.rgba(root.cCard.r, root.cCard.g, root.cCard.b, 0.85)
                    border.width: 1
                    border.color: pm.containsMouse ? root.cAccent : root.cBorder
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: iconName
                        isMask: true
                        color: root.cText
                    }
                    MouseArea {
                        id: pm
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: triggered()
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: label
                    color: root.cMuted
                    font.pixelSize: 11
                }
            }

            PwrPill { iconName: "system-suspend"; label: "Sleep"; visible: sddm.canSuspend; onTriggered: sddm.suspend() }
            PwrPill { iconName: "system-suspend-hibernate"; label: "Hibernate"; visible: sddm.canHibernate; onTriggered: sddm.hibernate() }
            PwrPill { iconName: "system-reboot"; label: "Restart"; visible: sddm.canReboot; onTriggered: sddm.reboot() }
            PwrPill { iconName: "system-shutdown"; label: "Shut Down"; visible: sddm.canPowerOff; onTriggered: sddm.powerOff() }
        }
    }

    // Virtual Keyboard panel
    Loader {
        id: inputPanel
        property bool keyboardVisible: item && item.status === Loader.Ready ? item.active : false
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        source: "VirtualKeyboard.qml"
        active: false
    }

    // ==================== FOOTER (Session / Layout / Virtual Keyboard / Battery) ====================
    RowLayout {
        id: footer
        anchors {
            bottom: parent.bottom
            left: parent.left
            right: parent.right
            margins: 12
        }
        spacing: 10

        PlasmaComponents3.ToolButton {
            text: "Virtual Keyboard"
            icon.name: inputPanel.active ? "input-keyboard-virtual-on" : "input-keyboard-virtual-off"
            onClicked: inputPanel.active = !inputPanel.active
        }

        SessionButton {
            id: sessionButton
        }

        KeyboardButton {
            id: keyboardButton
        }

        Item { Layout.fillWidth: true }

        Battery {}
    }
}
