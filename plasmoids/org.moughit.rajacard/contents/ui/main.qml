import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property color rajaGreen: "#00843D"
    readonly property color rajaGold: "#E6B84C"
    readonly property string surfaceMode: Plasmoid.configuration.surfaceMode || "m3pill"
    readonly property real surfAlpha: (Plasmoid.configuration.surfaceAlpha !== undefined) ? Plasmoid.configuration.surfaceAlpha : 0.92
    readonly property int cardRadius: (Plasmoid.configuration.cornerRadius !== undefined) ? Plasmoid.configuration.cornerRadius : 26
    readonly property int rawRimW: (Plasmoid.configuration.rimWidth !== undefined) ? Plasmoid.configuration.rimWidth : 2
    readonly property string fontFam: Plasmoid.configuration.fontFamily || "Space Grotesk"

    readonly property color cBaseBg: Qt.alpha(Plasmoid.configuration.surfaceColor || "#09140e", surfAlpha)
    readonly property color cBg: surfaceMode === "transparent"
        ? "transparent"
        : (surfaceMode === "m3pill" ? Qt.tint(cBaseBg, Qt.alpha(rajaGreen, 0.16)) : cBaseBg)
    readonly property int cardRimWidth: surfaceMode === "transparent" ? 0 : (surfaceMode === "m3pill" ? (rawRimW > 0 ? Math.max(2, rawRimW) : 0) : rawRimW)
    readonly property color cBorder: surfaceMode === "transparent"
        ? "transparent"
        : Qt.alpha(rajaGreen, 0.50)

    Timer {
        id: saveDebounce
        interval: 500
        repeat: false
        onTriggered: {
            Plasmoid.configuration.matchNote = noteEdit.text
            Plasmoid.configuration.writeConfig()
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 310
        Layout.minimumWidth: 240
        Layout.preferredHeight: Math.max(122, col.implicitHeight + 32)
        Layout.minimumHeight: 108
        implicitWidth: 310
        implicitHeight: Layout.preferredHeight

        Rectangle {
            id: card
            anchors.fill: parent
            radius: root.surfaceMode === "m3pill" ? Math.max(26, root.cardRadius) : root.cardRadius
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
                color: Qt.rgba(1, 1, 1, 0.16)
            }

            ColumnLayout {
                id: col
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 16
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    // Official Raja Club Athletic crest
                    Image {
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 48
                        source: Qt.resolvedUrl("../images/raja-logo.png")
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        asynchronous: true
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Text {
                            Layout.fillWidth: true
                            text: "RAJA CASABLANCA"
                            color: "#FFFFFF"
                            font.family: root.fontFam
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            Layout.preferredHeight: 20
                            Layout.preferredWidth: badgeTxt.implicitWidth + 16
                            radius: 10
                            color: root.rajaGreen
                            Text {
                                id: badgeTxt
                                anchors.centerIn: parent
                                text: "DIMA RAJA"
                                color: "#FFFFFF"
                                font.family: root.fontFam
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                font.letterSpacing: 1
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.alpha(root.rajaGold, 0.25)
                }

                TextEdit {
                    id: noteEdit
                    Layout.fillWidth: true
                    color: Qt.rgba(240 / 255, 245 / 255, 242 / 255, 0.88)
                    font.family: root.fontFam
                    font.pixelSize: 12
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    text: Plasmoid.configuration.matchNote || "Stade Mohammed V · Next match soon"
                    onTextChanged: if (activeFocus) saveDebounce.restart()
                }
            }
        }
    }
}
