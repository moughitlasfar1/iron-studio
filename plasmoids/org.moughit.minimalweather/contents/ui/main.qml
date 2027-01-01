import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property string surfaceMode: Plasmoid.configuration.surfaceMode || "transparent"
    readonly property real surfAlpha: (Plasmoid.configuration.surfaceAlpha !== undefined) ? Plasmoid.configuration.surfaceAlpha : 0.85
    readonly property int cardRadius: (Plasmoid.configuration.cornerRadius !== undefined) ? Plasmoid.configuration.cornerRadius : 22
    readonly property int rawRimW: (Plasmoid.configuration.rimWidth !== undefined) ? Plasmoid.configuration.rimWidth : 1
    readonly property color cAccent: Plasmoid.configuration.accentColor || "#B8B4F2"
    readonly property color cRawBg: Plasmoid.configuration.surfaceColor || "#1E1E38"
    readonly property bool isLightSurface: (0.299 * cRawBg.r + 0.587 * cRawBg.g + 0.114 * cRawBg.b) > 0.58
    readonly property color cBaseBg: Qt.alpha(cRawBg, surfAlpha)
    readonly property color cBg: surfaceMode === "transparent"
        ? "transparent"
        : (surfaceMode === "m3pill" ? Qt.tint(cBaseBg, Qt.alpha(cAccent, 0.12)) : cBaseBg)
    readonly property int cardRimWidth: surfaceMode === "transparent" ? 0 : (surfaceMode === "m3pill" ? (rawRimW > 0 ? Math.max(2, rawRimW) : 0) : rawRimW)
    readonly property color cBorder: surfaceMode === "transparent"
        ? "transparent"
        : (surfaceMode === "m3pill" ? Qt.alpha(cAccent, 0.34) : Qt.alpha(Plasmoid.configuration.rimColor || "#383861", Plasmoid.configuration.rimAlpha !== undefined ? Plasmoid.configuration.rimAlpha : 1.0))
    readonly property color cText: Plasmoid.configuration.textColor || (isLightSurface ? "#2B2520" : "#ECEBFF")
    readonly property color cMuted: Plasmoid.configuration.mutedColor || (isLightSurface ? "#6E655D" : "#A8A4CC")
    readonly property string fontFam: Plasmoid.configuration.fontFamily || "Inter"

    property string condText: "Clear"
    property string tempText: "--°C"
    property string iconName: "weather-clear-night-symbolic"
    property bool _alive: true
    property var _activeXhr: null

    function mapWmo(code, isDay) {
        if (code === 0) return ["Clear", isDay ? "weather-clear-symbolic" : "weather-clear-night-symbolic"]
        if (code <= 2) return ["Partly Cloudy", isDay ? "weather-few-clouds-symbolic" : "weather-few-clouds-night-symbolic"]
        if (code === 3) return ["Overcast", "weather-clouds-symbolic"]
        if (code === 45 || code === 48) return ["Fog", "weather-fog-symbolic"]
        if (code >= 51 && code <= 67) return ["Rain", "weather-showers-symbolic"]
        if (code >= 71 && code <= 77) return ["Snow", "weather-snow-symbolic"]
        if (code >= 80 && code <= 82) return ["Showers", "weather-showers-scattered-symbolic"]
        if (code >= 95) return ["Storm", "weather-storm-symbolic"]
        return ["Cloudy", "weather-clouds-symbolic"]
    }

    function fetchWeather() {
        if (!root || !root._alive) return
        if (root._activeXhr) {
            try { root._activeXhr.abort() } catch (e) {}
            root._activeXhr = null
        }
        const lat = Plasmoid.configuration.latitude || 34.261
        const lon = Plasmoid.configuration.longitude || -6.5802
        const url = "https://api.open-meteo.com/v1/forecast?latitude=" + lat
            + "&longitude=" + lon + "&current=temperature_2m,weather_code,is_day"
        const xhr = new XMLHttpRequest()
        root._activeXhr = xhr
        xhr.open("GET", url, true)
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== 4) return
            if (!root || !root._alive) return
            if (root._activeXhr === xhr) root._activeXhr = null
            if (xhr.status === 200) {
                try {
                    const data = JSON.parse(xhr.responseText)
                    const cur = data.current
                    if (!cur) return
                    root.tempText = Math.round(cur.temperature_2m) + "°C"
                    const m = root.mapWmo(Number(cur.weather_code || 0), Number(cur.is_day || 0) === 1)
                    root.condText = m[0]
                    root.iconName = m[1]
                } catch (e) {
                    if (root && root._alive) root.condText = "Offline"
                }
            }
        }
        xhr.send()
    }

    Component.onCompleted: fetchWeather()

    Component.onDestruction: {
        root._alive = false
        if (root._activeXhr) {
            try { root._activeXhr.abort() } catch (e) {}
            root._activeXhr = null
        }
    }

    Timer {
        interval: 1800000
        repeat: true
        running: true
        onTriggered: root.fetchWeather()
    }

    Plasma5Support.DataSource {
        id: launcher
        engine: "executable"
        onNewData: function (sourceName, data) {
            disconnectSource(sourceName)
        }
        function openDetail(cityName) {
            const safeCity = String(cityName || "Kenitra").replace(/[^a-zA-Z0-9 '\-]/g, "")
            connectSource("systemd-run --user --scope \"$HOME/.local/bin/iron-weather-app\" --city \"" + safeCity + "\"")
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 280
        Layout.minimumWidth: 200
        Layout.preferredHeight: 96
        Layout.minimumHeight: 76
        implicitWidth: 280
        implicitHeight: 96

        Rectangle {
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

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 14

                Kirigami.Icon {
                    source: root.iconName
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    isMask: true
                    color: root.cAccent
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: (Plasmoid.configuration.city || "Kenitra").toUpperCase()
                        color: root.cText
                        font.family: root.fontFam
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        font.letterSpacing: 3
                    }

                    Text {
                        text: root.condText + "  " + root.tempText
                        color: root.cMuted
                        font.family: root.fontFam
                        font.pixelSize: 13
                        font.features: ({ "tnum": 1 })
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.fetchWeather()
                    launcher.openDetail(Plasmoid.configuration.city || "Kenitra")
                }
            }
        }
    }
}
