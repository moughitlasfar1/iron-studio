import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.private.mpris as Mpris
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property string fontFam: Plasmoid.configuration.fontFamily || "Space Grotesk"
    readonly property string mediaStyle: Plasmoid.configuration.mediaStyle || "card"
    readonly property string surfaceMode: Plasmoid.configuration.surfaceMode || "m3pill"
    readonly property real surfAlpha: (Plasmoid.configuration.surfaceAlpha !== undefined) ? Plasmoid.configuration.surfaceAlpha : 0.90
    readonly property int cardRadius: (Plasmoid.configuration.cornerRadius !== undefined) ? Plasmoid.configuration.cornerRadius : 24
    readonly property int rawRimW: (Plasmoid.configuration.rimWidth !== undefined) ? Plasmoid.configuration.rimWidth : 1
    readonly property color cAccent: Plasmoid.configuration.accentColor || "#94e2d5"
    readonly property color cBaseBg: Qt.alpha(Plasmoid.configuration.surfaceColor || "#0b0d12", surfAlpha)
    readonly property color cBg: surfaceMode === "transparent"
        ? "transparent"
        : (surfaceMode === "m3pill" ? Qt.tint(cBaseBg, Qt.alpha(cAccent, 0.12)) : cBaseBg)
    readonly property int cardRimWidth: surfaceMode === "transparent" ? 0 : (surfaceMode === "m3pill" ? (rawRimW > 0 ? Math.max(2, rawRimW) : 0) : rawRimW)
    readonly property color cBorder: surfaceMode === "transparent"
        ? "transparent"
        : (surfaceMode === "m3pill" ? Qt.alpha(cAccent, 0.34) : Qt.alpha(Plasmoid.configuration.rimColor || "#cdd6f4", Plasmoid.configuration.rimAlpha !== undefined ? Plasmoid.configuration.rimAlpha : 0.14))
    readonly property color cText: "#cdd6f4"
    readonly property color cSubtext: "#9aa3bd"

    Mpris.Mpris2Model { id: mprisModel }
    readonly property var player: mprisModel.currentPlayer
    readonly property bool hasMedia: !!player
        && ((player.track || "").length > 0)
        && player.playbackStatus !== Mpris.PlaybackStatus.Stopped
    readonly property bool isPlaying: !!player && player.playbackStatus === Mpris.PlaybackStatus.Playing
    property real mediaPos: 0
    property int pulseStep: 0

    // Lightweight pure-QML playback pulse (zero FFT / GPU shaders; stopped when paused)
    Timer {
        interval: 240
        repeat: true
        running: root.hasMedia && root.isPlaying && root.mediaStyle === "card"
        onTriggered: root.pulseStep = (root.pulseStep + 1) % 4
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.hasMedia && root.isPlaying && root.mediaStyle === "card"
        triggeredOnStart: true
        onTriggered: {
            if (root.player) {
                root.player.updatePosition()
                root.mediaPos = root.player.position || 0
            }
        }
    }
    onPlayerChanged: mediaPos = player ? (player.position || 0) : 0

    fullRepresentation: Item {
        Layout.preferredWidth: 310
        Layout.minimumWidth: 240
        Layout.preferredHeight: root.mediaStyle === "mond" ? mondCol.implicitHeight + 16 : card.implicitHeight
        Layout.minimumHeight: root.mediaStyle === "mond" ? 56 : card.implicitHeight
        implicitWidth: 310
        implicitHeight: Layout.preferredHeight

        // Style 1: M3 Expressive Card (with lightweight animated pulse bars)
        Rectangle {
            id: card
            visible: root.mediaStyle === "card"
            width: parent.width
            implicitHeight: col.implicitHeight + 28
            height: implicitHeight
            radius: root.surfaceMode === "m3pill" ? Math.max(24, root.cardRadius) : root.cardRadius
            color: root.cBg
            border.width: root.cardRimWidth
            border.color: root.cBorder
            clip: true

            Rectangle {
                visible: root.surfaceMode === "glossy" && root.surfAlpha > 0.15
                height: 1
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: Math.min(20, parent.radius)
                anchors.rightMargin: Math.min(20, parent.radius)
                color: Qt.rgba(1, 1, 1, 0.14)
            }

            ColumnLayout {
                id: col
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: 52
                        radius: 14
                        color: Qt.rgba(255, 255, 255, 0.06)
                        clip: true

                        Image {
                            id: art
                            anchors.fill: parent
                            source: root.hasMedia && root.player ? (root.player.artUrl || "") : ""
                            fillMode: Image.PreserveAspectCrop
                            visible: source !== "" && status === Image.Ready
                        }
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: root.hasMedia && root.player ? (root.player.iconName || "audio-x-generic") : "audio-x-generic-symbolic"
                            width: 24
                            height: 24
                            visible: !art.visible
                            isMask: !root.hasMedia
                            color: root.cSubtext
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            text: root.hasMedia && root.player ? (root.player.track || "Unknown Track") : "Nothing playing"
                            color: root.cText
                            font.family: root.fontFam
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.hasMedia && root.player ? (root.player.artist || root.player.identity || "") : "Open a player to start"
                            color: root.cSubtext
                            font.family: root.fontFam
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    // 4 lightweight animated pulse bars (visible when playing)
                    Row {
                        visible: root.hasMedia && root.isPlaying
                        spacing: 3
                        Layout.alignment: Qt.AlignVCenter
                        Repeater {
                            model: 4
                            Rectangle {
                                required property int index
                                width: 3
                                height: [8, 15, 11, 17][(root.pulseStep + index) % 4]
                                radius: 2
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.cAccent
                                Behavior on height { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }

                Item {
                    visible: root.hasMedia && !!root.player && (root.player.length || 0) > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 8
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
                            width: parent.width * Math.max(0, Math.min(1, root.mediaPos / Math.max(1, root.player ? root.player.length : 1)))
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

                RowLayout {
                    Layout.fillWidth: true
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 16
                        color: pMa.containsMouse ? Qt.rgba(255, 255, 255, 0.08) : "transparent"
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: "media-skip-backward-symbolic"
                            width: 16
                            height: 16
                            isMask: true
                            color: root.cText
                        }
                        MouseArea {
                            id: pMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.player) root.player.Previous()
                        }
                    }
                    Rectangle {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        radius: 19
                        color: root.cAccent
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: root.isPlaying ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                            width: 18
                            height: 18
                            isMask: true
                            color: "#0b0d12"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.player) root.player.PlayPause()
                        }
                    }
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 16
                        color: nMa.containsMouse ? Qt.rgba(255, 255, 255, 0.08) : "transparent"
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: "media-skip-forward-symbolic"
                            width: 16
                            height: 16
                            isMask: true
                            color: root.cText
                        }
                        MouseArea {
                            id: nMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.player) root.player.Next()
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
            }
        }

        // Style 2: Mond Floating Text (ultra-clean transparent typography, zero box)
        ColumnLayout {
            id: mondCol
            visible: root.mediaStyle === "mond"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }
                Rectangle {
                    visible: root.hasMedia && root.isPlaying
                    Layout.preferredWidth: 6
                    Layout.preferredHeight: 6
                    radius: 3
                    color: root.cAccent
                }
                Text {
                    text: root.hasMedia && root.player ? (root.player.track || "") : "NO MEDIA PLAYING"
                    color: root.cText
                    font.family: root.fontFam
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                    Layout.maximumWidth: 280
                }
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: root.hasMedia && root.player ? (root.player.artist || root.player.identity || "") : "Click to resume player"
                color: root.cSubtext
                font.family: root.fontFam
                font.pixelSize: 11
                font.letterSpacing: 1
                elide: Text.ElideRight
            }
        }

        MouseArea {
            visible: root.mediaStyle === "mond"
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: if (root.player) root.player.PlayPause()
        }
    }
}
