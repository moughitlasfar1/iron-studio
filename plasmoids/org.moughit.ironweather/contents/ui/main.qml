import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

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

    property string tempText: "--°"
    property string feelsText: ""
    property string condText: "Loading…"
    property string iconName: "weather-few-clouds-symbolic"
    property string windText: ""

    function mapWmo(code) {
        if (code === 0) return ["Clear", "weather-clear-symbolic"]
        if (code <= 2) return ["Partly Cloudy", "weather-few-clouds-symbolic"]
        if (code === 3) return ["Overcast", "weather-clouds-symbolic"]
        if (code === 45 || code === 48) return ["Fog", "weather-fog-symbolic"]
        if (code >= 51 && code <= 67) return ["Rain", "weather-showers-symbolic"]
        if (code >= 71 && code <= 77) return ["Snow", "weather-snow-symbolic"]
        if (code >= 80 && code <= 82) return ["Showers", "weather-showers-scattered-symbolic"]
        if (code >= 95) return ["Storm", "weather-storm-symbolic"]
        return ["Cloudy", "weather-clouds-symbolic"]
    }

    function fetchWeather() {
        const lat = Plasmoid.configuration.latitude || 34.261
        const lon = Plasmoid.configuration.longitude || -6.5802
        const url = "https://api.open-meteo.com/v1/forecast?latitude=" + lat
            + "&longitude=" + lon + "&current=temperature_2m,apparent_temperature,weather_code,wind_speed_10m"
        const xhr = new XMLHttpRequest()
        xhr.open("GET", url, true)
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== 4) return
            if (xhr.status === 200) {
                try {
                    const data = JSON.parse(xhr.responseText)
                    const cur = data.current || {}
                    root.tempText = Math.round(cur.temperature_2m) + "°"
                    root.feelsText = "Feels " + Math.round(cur.apparent_temperature) + "°"
                    root.windText = Math.round(cur.wind_speed_10m) + " km/h"
                    const m = root.mapWmo(Number(cur.weather_code || 0))
                    root.condText = m[0]
                    root.iconName = m[1]
                } catch (e) {
                    root.condText = "Offline"
                }
            } else {
                root.condText = "Offline"
            }
        }
        xhr.send()
    }

    Component.onCompleted: fetchWeather()

    Timer {
        interval: 1800000
        repeat: true
        running: true
        onTriggered: root.fetchWeather()
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 260
        Layout.minimumWidth: 220
        Layout.preferredHeight: card.implicitHeight
        Layout.minimumHeight: card.implicitHeight
        implicitWidth: 260
        implicitHeight: card.implicitHeight

        Rectangle {
            id: card
            width: parent.width
            implicitHeight: col.implicitHeight + 32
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
                anchors.margins: 16
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: (Plasmoid.configuration.city || "Kenitra").toUpperCase()
                        color: root.cSubtext
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1
                    }
                    Kirigami.Icon {
                        source: "view-refresh-symbolic"
                        width: 14; height: 14
                        isMask: true; color: root.cSubtext
                        opacity: refMa.containsMouse ? 1.0 : 0.6
                        MouseArea {
                            id: refMa; anchors.fill: parent; anchors.margins: -5
                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.fetchWeather()
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Kirigami.Icon {
                        source: root.iconName
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        isMask: true
                        color: root.cAccent
                    }
                    Text {
                        text: root.tempText
                        color: root.cText
                        font.family: root.fontFam
                        font.pixelSize: 40
                        font.weight: Font.Light
                        font.features: ({ "tnum": 1 })
                    }
                    Item { Layout.fillWidth: true }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: root.condText
                        color: root.cText
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.feelsText + (root.windText ? " · " + root.windText : "")
                        color: root.cSubtext
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
