/*
    SPDX-FileCopyrightText: 2016 David Edmundson <davidedmundson@kde.org>
    SPDX-License-Identifier: LGPL-2.0-or-later
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2

import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker

import org.kde.breeze.components

SessionManagementScreen {
    id: sessionManager

    property alias passwordInputVisible: passwordLayout.visible
    readonly property alias mainPasswordBox: passwordBox
    property bool lockScreenUiVisible: false
    property alias showPassword: passwordBox.showPassword
    property color ironAccent: "#57e389"
    property bool compactPill: false

    property int visibleBoundary: mapFromItem(loginButton, 0, 0).y
    onHeightChanged: visibleBoundary = mapFromItem(loginButton, 0, 0).y + loginButton.height + Kirigami.Units.smallSpacing

    signal passwordResult(string password)

    onUserSelected: {
        const nextControl = (passwordBox.visible ? passwordBox : loginButton);
        nextControl.forceActiveFocus(Qt.TabFocusReason);
    }

    function startLogin() {
        const password = passwordBox.text;
        loginButton.forceActiveFocus();
        passwordBox.showPassword = false;
        passwordResult(password);
    }

    RowLayout {
        id: passwordLayout
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: sessionManager.compactPill ? 42 : 46
            radius: Layout.preferredHeight / 2
            color: Qt.rgba(16 / 255, 20 / 255, 28 / 255, 0.90)
            border.width: passwordBox.activeFocus ? 1.5 : 1
            border.color: passwordBox.activeFocus
                ? Qt.alpha(sessionManager.ironAccent, 0.78)
                : Qt.rgba(205 / 255, 214 / 255, 244 / 255, 0.18)

            Behavior on border.color {
                ColorAnimation { duration: 140 }
            }

            PlasmaExtras.PasswordField {
                id: passwordBox
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 10
                font.pointSize: sessionManager.compactPill
                    ? Kirigami.Theme.defaultFont.pointSize
                    : Kirigami.Theme.defaultFont.pointSize + 1
                color: "#F0F4FC"
                placeholderTextColor: Qt.rgba(205 / 255, 214 / 255, 244 / 255, 0.52)
                selectionColor: Qt.alpha(sessionManager.ironAccent, 0.35)
                selectedTextColor: "#FFFFFF"
                background: Item {}
                text: PasswordSync.password
                placeholderText: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:placeholder in text field", "Password")
                focus: true
                cursorVisible: visible

                onAccepted: {
                    if (sessionManager.lockScreenUiVisible) {
                        sessionManager.startLogin();
                    }
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Left && !text) {
                        sessionManager.userList.decrementCurrentIndex();
                        event.accepted = true;
                    }
                    if (event.key === Qt.Key_Right && !text) {
                        sessionManager.userList.incrementCurrentIndex();
                        event.accepted = true;
                    }
                }

                Connections {
                    target: root
                    function onClearPassword() {
                        passwordBox.forceActiveFocus();
                        passwordBox.text = "";
                        passwordBox.text = Qt.binding(() => PasswordSync.password);
                    }
                    function onNotificationRepeated() {
                        sessionManager.playHighlightAnimation();
                    }
                }
            }
        }

        Binding {
            target: PasswordSync
            property: "password"
            value: passwordBox.text
        }

        Rectangle {
            id: loginButton
            focus: true
            Accessible.name: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button accessible only", "Unlock")
            Layout.preferredHeight: sessionManager.compactPill ? 42 : 46
            Layout.preferredWidth: Layout.preferredHeight
            radius: Layout.preferredHeight / 2
            color: unlockArea.pressed
                ? Qt.alpha(sessionManager.ironAccent, 0.80)
                : (unlockArea.containsMouse ? sessionManager.ironAccent : Qt.rgba(16 / 255, 20 / 255, 28 / 255, 0.90))
            border.width: 1
            border.color: unlockArea.containsMouse
                ? sessionManager.ironAccent
                : Qt.alpha(sessionManager.ironAccent, 0.55)

            Behavior on color {
                ColorAnimation { duration: 120 }
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 18
                height: 18
                source: LayoutMirroring.enabled ? "go-previous-symbolic" : "go-next-symbolic"
                isMask: true
                color: unlockArea.containsMouse ? "#0B0D12" : "#F0F4FC"
            }

            MouseArea {
                id: unlockArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sessionManager.startLogin()
            }

            Keys.onEnterPressed: sessionManager.startLogin()
            Keys.onReturnPressed: sessionManager.startLogin()
        }
    }

    component FailableLabel : PlasmaComponents3.Label {
        id: _failableLabel
        required property int kind
        required property string label

        visible: authenticator.authenticatorTypes & kind
        text: label
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        Layout.fillWidth: true

        RejectPasswordAnimation {
            id: _rejectAnimation
            target: _failableLabel
            onFinished: _timer.restart()
        }

        Connections {
            target: authenticator
            function onNoninteractiveError(kind, authenticator) {
                if (kind & _failableLabel.kind) {
                    _failableLabel.text = Qt.binding(() => authenticator.errorMessage);
                    _rejectAnimation.start();
                }
            }
        }
        Timer {
            id: _timer
            interval: Kirigami.Units.humanMoment
            onTriggered: {
                _failableLabel.text = Qt.binding(() => _failableLabel.label);
            }
        }
    }

    FailableLabel {
        kind: ScreenLocker.Authenticator.Fingerprint
        label: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:usagetip", "(or scan your fingerprint on the reader)")
    }
    FailableLabel {
        kind: ScreenLocker.Authenticator.Smartcard
        label: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:usagetip", "(or scan your smartcard)")
    }
}
