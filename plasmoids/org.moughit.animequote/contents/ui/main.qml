import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property string surfaceMode: Plasmoid.configuration.surfaceMode || "glossy"
    readonly property real surfAlpha: (Plasmoid.configuration.surfaceAlpha !== undefined) ? Plasmoid.configuration.surfaceAlpha : 0.84
    readonly property int cardRadius: (Plasmoid.configuration.cornerRadius !== undefined) ? Plasmoid.configuration.cornerRadius : 22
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
    readonly property string fontFam: Plasmoid.configuration.fontFamily || "Space Grotesk"

    readonly property var quotes: [
        { q: "Stand proud. You are strong.", a: "Ryomen Sukuna · Jujutsu Kaisen" },
        { q: "A lesson without pain is meaningless.", a: "Edward Elric · Fullmetal Alchemist" },
        { q: "I alone level up.", a: "Sung Jin-Woo · Solo Leveling" },
        { q: "If you don’t fight, you can’t win.", a: "Eren Yeager · Attack on Titan" },
        { q: "I’m gonna be King of the Pirates!", a: "Monkey D. Luffy · One Piece" },
        { q: "Hard work is worthless for those that don’t believe in themselves.", a: "Naruto Uzumaki · Naruto" },
        { q: "Throughout Heaven and Earth, I alone am the honored one.", a: "Satoru Gojo · Jujutsu Kaisen" }
    ]

    property bool editing: false
    readonly property int qIdx: Math.abs(Plasmoid.configuration.quoteIndex || 0) % quotes.length
    readonly property bool hasCustom: (Plasmoid.configuration.customQuote || "").trim().length > 0
    readonly property string activeQuote: hasCustom ? Plasmoid.configuration.customQuote : quotes[qIdx].q
    readonly property string activeAuthor: hasCustom ? (Plasmoid.configuration.customAuthor || "Custom") : quotes[qIdx].a

    function nextQuote() {
        Plasmoid.configuration.customQuote = ""
        Plasmoid.configuration.customAuthor = ""
        Plasmoid.configuration.quoteIndex = (qIdx + 1) % quotes.length
        Plasmoid.configuration.writeConfig()
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 340
        Layout.minimumWidth: 250
        Layout.preferredHeight: Math.max(114, col.implicitHeight + 32)
        Layout.minimumHeight: 96
        implicitWidth: 340
        implicitHeight: Layout.preferredHeight

        Rectangle {
            id: card
            anchors.fill: parent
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

            // Signature accent left slash bar
            Rectangle {
                width: 3
                radius: 2
                color: root.cAccent
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: 15
                anchors.topMargin: 18
                anchors.bottomMargin: 18
            }

            MouseArea {
                anchors.fill: parent
                enabled: !root.editing
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.nextQuote()
                id: cardMa
            }

            ColumnLayout {
                id: col
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 28
                anchors.rightMargin: 16
                spacing: 6

                // Display mode
                Text {
                    visible: !root.editing
                    Layout.fillWidth: true
                    text: "“" + root.activeQuote + "”"
                    color: "#eef1f8"
                    font.family: root.fontFam
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    wrapMode: Text.Wrap
                    lineHeight: 1.25
                }

                RowLayout {
                    visible: !root.editing
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: "— " + root.activeAuthor
                        color: root.cAccent
                        font.family: root.fontFam
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Kirigami.Icon {
                        source: "edit-entry-symbolic"
                        Layout.preferredWidth: 14
                        Layout.preferredHeight: 14
                        isMask: true
                        color: "#9aa3bd"
                        opacity: (cardMa.containsMouse || editMa.containsMouse) ? 0.95 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        MouseArea {
                            id: editMa
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                quoteEdit.text = Plasmoid.configuration.customQuote || root.activeQuote
                                authorEdit.text = Plasmoid.configuration.customAuthor || root.activeAuthor
                                root.editing = true
                            }
                        }
                    }
                }

                // Inline custom quote editor
                TextInput {
                    id: quoteEdit
                    visible: root.editing
                    Layout.fillWidth: true
                    color: "#eef1f8"
                    font.family: root.fontFam
                    font.pixelSize: 12
                    wrapMode: TextInput.Wrap
                    selectByMouse: true
                }
                TextInput {
                    id: authorEdit
                    visible: root.editing
                    Layout.fillWidth: true
                    color: root.cAccent
                    font.family: root.fontFam
                    font.pixelSize: 11
                    selectByMouse: true
                }
                RowLayout {
                    visible: root.editing
                    Layout.fillWidth: true
                    spacing: 6
                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: 52
                        radius: 11
                        color: root.cAccent
                        Text { anchors.centerIn: parent; text: "Save"; color: "#0b0d12"; font.pixelSize: 11; font.weight: Font.Bold }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Plasmoid.configuration.customQuote = quoteEdit.text.trim()
                                Plasmoid.configuration.customAuthor = authorEdit.text.trim()
                                Plasmoid.configuration.writeConfig()
                                root.editing = false
                            }
                        }
                    }
                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: 58
                        radius: 11
                        color: Qt.rgba(255, 255, 255, 0.10)
                        Text { anchors.centerIn: parent; text: "Rotate"; color: "#cdd6f4"; font.pixelSize: 11 }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.editing = false
                                root.nextQuote()
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
            }
        }
    }
}
