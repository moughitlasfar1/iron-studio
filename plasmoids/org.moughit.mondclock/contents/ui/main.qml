import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property string surfaceMode: Plasmoid.configuration.surfaceMode || "transparent"
    readonly property real surfAlpha: (Plasmoid.configuration.surfaceAlpha !== undefined) ? Plasmoid.configuration.surfaceAlpha : 0.85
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
        : (surfaceMode === "m3pill" ? Qt.alpha(cAccent, 0.34) : Qt.alpha(Plasmoid.configuration.rimColor || "#cdd6f4", Plasmoid.configuration.rimAlpha !== undefined ? Plasmoid.configuration.rimAlpha : 0.16))

    readonly property string displayFont: "Michroma"
    readonly property string subFont: "Space Grotesk"

    property string dayStr: formatDay()
    property string dateStr: formatDate()
    property string timeStr: formatTime()

    function formatDay() {
        const d = new Date()
        const days = ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"]
        return days[d.getDay()]
    }

    function formatDate() {
        const d = new Date()
        const months = ["JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE", "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"]
        return d.getDate() + " " + months[d.getMonth()] + ", " + d.getFullYear()
    }

    function formatTime() {
        const d = new Date()
        return "- " + String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0") + " -"
    }

    function msToNextMinute() {
        const d = new Date()
        return Math.max(250, (60 - d.getSeconds()) * 1000 - d.getMilliseconds() + 50)
    }

    Timer {
        interval: root.msToNextMinute()
        repeat: false
        running: true
        triggeredOnStart: true
        onTriggered: {
            root.dayStr = root.formatDay()
            root.dateStr = root.formatDate()
            root.timeStr = root.formatTime()
            interval = root.msToNextMinute()
            restart()
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 560
        Layout.minimumWidth: 360
        Layout.preferredHeight: Math.max(150, col.implicitHeight + 40)
        Layout.minimumHeight: 130
        implicitWidth: 560
        implicitHeight: Layout.preferredHeight

        Rectangle {
            id: card
            anchors.fill: parent
            radius: root.surfaceMode === "m3pill" ? Math.max(28, root.cardRadius) : root.cardRadius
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
                anchors.leftMargin: Math.min(24, parent.radius)
                anchors.rightMargin: Math.min(24, parent.radius)
                color: Qt.rgba(1, 1, 1, 0.15)
            }

            ColumnLayout {
                id: col
                anchors.centerIn: parent
                width: parent.width - 36
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root.dayStr
                    color: "#f4f6fb"
                    font.family: root.displayFont
                    font.pixelSize: 42
                    font.letterSpacing: 14
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 22
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root.dateStr
                    color: root.cAccent
                    font.family: root.subFont
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    font.letterSpacing: 4
                }

                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    horizontalAlignment: Text.AlignHCenter
                    text: root.timeStr
                    color: Qt.rgba(235 / 255, 240 / 255, 250 / 255, 0.90)
                    font.family: root.subFont
                    font.pixelSize: 18
                    font.weight: Font.Medium
                    font.letterSpacing: 3
                    font.features: ({ "tnum": 1 })
                }
            }
        }
    }
}
