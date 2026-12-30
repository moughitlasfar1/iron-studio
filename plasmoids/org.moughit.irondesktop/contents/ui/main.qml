import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property bool isHiddenMode: Plasmoid.configuration.hiddenByMode === true
    readonly property string modeLabel: Plasmoid.configuration.modeLabel || "Standard"
    readonly property string clockStyle: Plasmoid.configuration.clockStyle || "stacked"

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
    readonly property color cDivider: Qt.rgba(205 / 255, 214 / 255, 244 / 255, 0.08)
    readonly property color cText: "#cdd6f4"
    readonly property color cSubtext: "#9aa3bd"

    property string timeStr: formatTime()
    property string dateStr: formatDate()

    function formatTime() {
        const d = new Date()
        return String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0")
    }

    function formatDate() {
        const d = new Date()
        const days = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
        const months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
        return days[d.getDay()] + " · " + d.getDate() + " " + months[d.getMonth()]
    }

    function msToNextMinute() {
        const d = new Date()
        return Math.max(250, (60 - d.getSeconds()) * 1000 - d.getMilliseconds() + 50)
    }

    Timer {
        id: minuteSyncTimer
        interval: root.msToNextMinute()
        repeat: false
        running: !root.isHiddenMode
        triggeredOnStart: true
        onTriggered: {
            root.timeStr = root.formatTime()
            root.dateStr = root.formatDate()
            interval = root.msToNextMinute()
            restart()
        }
    }

    fullRepresentation: Item {
        readonly property int targetW: root.clockStyle === "pill" ? 280 : (root.clockStyle === "horizontal" ? 330 : 310)
        Layout.preferredWidth: targetW
        Layout.minimumWidth: 220
        Layout.preferredHeight: card.implicitHeight
        Layout.minimumHeight: card.implicitHeight
        implicitWidth: targetW
        implicitHeight: card.implicitHeight

        opacity: root.isHiddenMode ? 0 : 1
        visible: opacity > 0.01

        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Rectangle {
            id: card
            width: parent.width
            implicitHeight: root.clockStyle === "pill"
                ? pillRow.implicitHeight + 24
                : (root.clockStyle === "horizontal" ? horizRow.implicitHeight + 30 : stackCol.implicitHeight + 34)
            height: implicitHeight
            radius: root.clockStyle === "pill" ? height / 2 : (root.surfaceMode === "m3pill" ? Math.max(24, root.cardRadius) : root.cardRadius)
            color: root.cBg
            border.width: root.cardRimWidth
            border.color: root.cBorder
            clip: true

            // Subtle blur-free top glass specular edge (glossy mode only)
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

            // Style 1: Stacked (default)
            ColumnLayout {
                id: stackCol
                visible: root.clockStyle === "stacked"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 18
                spacing: 6

                Text {
                    text: root.timeStr
                    color: root.cText
                    font.family: root.fontFam
                    font.pixelSize: 54
                    font.weight: Font.Light
                    font.features: ({ "tnum": 1 })
                }

                RowLayout {
                    spacing: 6
                    Rectangle { width: 6; height: 6; radius: 3; color: root.cAccent }
                    Text {
                        text: root.dateStr
                        color: root.cSubtext
                        font.family: root.fontFam
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    Layout.bottomMargin: 6
                    height: 1
                    color: root.cDivider
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        text: "Kenitra · Africa/Casablanca"
                        color: root.cSubtext
                        font.family: root.fontFam
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        height: 20
                        width: modeTxt.implicitWidth + 14
                        radius: 10
                        color: Qt.alpha(root.cAccent, 0.14)
                        border.width: 1
                        border.color: Qt.alpha(root.cAccent, 0.28)
                        Text {
                            id: modeTxt
                            anchors.centerIn: parent
                            text: root.modeLabel
                            color: root.cAccent
                            font.family: root.fontFam
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }

            // Style 2: Horizontal
            RowLayout {
                id: horizRow
                visible: root.clockStyle === "horizontal"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 18
                spacing: 16

                    Text {
                        text: root.timeStr
                        color: root.cText
                        font.family: root.fontFam
                        font.pixelSize: 40
                        font.weight: Font.Light
                        font.features: ({ "tnum": 1 })
                    }

                Rectangle { width: 1; height: 34; color: root.cDivider }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: root.dateStr
                        color: root.cAccent
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1
                    }
                    Text {
                        text: "Kenitra · " + root.modeLabel
                        color: root.cSubtext
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
            }

            // Style 3: Centered Pill
            RowLayout {
                id: pillRow
                visible: root.clockStyle === "pill"
                anchors.centerIn: parent
                spacing: 10

                Text {
                    text: root.timeStr
                    color: root.cText
                    font.family: root.fontFam
                    font.pixelSize: 24
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
                Rectangle { width: 5; height: 5; radius: 3; color: root.cAccent }
                Text {
                    text: root.dateStr
                    color: root.cSubtext
                    font.family: root.fontFam
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1
                }
            }
        }
    }
}
