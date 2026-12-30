import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property string fontFam: Plasmoid.configuration.fontFamily || Qt.application.font.family
    readonly property string surfaceMode: Plasmoid.configuration.surfaceMode || "glossy"
    readonly property real surfAlpha: (Plasmoid.configuration.surfaceAlpha !== undefined) ? Plasmoid.configuration.surfaceAlpha : 0.88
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
        : (surfaceMode === "m3pill" ? Qt.alpha(cAccent, 0.34) : Qt.alpha(Plasmoid.configuration.rimColor || "#cdd6f4", Plasmoid.configuration.rimAlpha !== undefined ? Plasmoid.configuration.rimAlpha : 0.12))
    readonly property color cText: "#cdd6f4"
    readonly property color cSubtext: "#9aa3bd"

    Timer {
        id: saveDebounce
        interval: 500
        repeat: false
        onTriggered: {
            Plasmoid.configuration.noteText = editor.text
            Plasmoid.configuration.writeConfig()
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 280
        Layout.minimumWidth: 220
        Layout.preferredHeight: card.implicitHeight
        Layout.minimumHeight: 110
        implicitWidth: 280
        implicitHeight: card.implicitHeight

        Rectangle {
            id: card
            width: parent.width
            implicitHeight: Math.max(120, col.implicitHeight + 32)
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
                anchors.fill: parent
                anchors.margins: 16
                spacing: 8

                RowLayout {
                    spacing: 6
                    Rectangle { width: 6; height: 6; radius: 3; color: root.cAccent }
                    Text {
                        text: "DAILY FOCUS"
                        color: root.cSubtext
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1
                    }
                }

                TextEdit {
                    id: editor
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: root.cText
                    font.family: root.fontFam
                    font.pixelSize: 13
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    text: Plasmoid.configuration.noteText || ""
                    onTextChanged: if (activeFocus) saveDebounce.restart()
                }
            }
        }
    }
}
