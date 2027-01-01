import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property string surfaceMode: Plasmoid.configuration.surfaceMode || "glossy"
    readonly property color cSurface: Plasmoid.configuration.surfaceColor || "#1E1E38"
    readonly property color cAccent: Plasmoid.configuration.accentColor || "#B8B4F2"
    readonly property color cAccent2: Plasmoid.configuration.secondaryAccent || "#F2B8D0"
    readonly property color cRim: Plasmoid.configuration.rimColor || "#383861"
    readonly property real rimAlpha: (Plasmoid.configuration.rimAlpha !== undefined) ? Plasmoid.configuration.rimAlpha : 1.0
    readonly property color cBorder: Qt.alpha(cRim, rimAlpha)

    function isLightColor(c) {
        return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) > 0.58
    }

    readonly property color cHandHour: isLightColor(cAccent)
        ? (isLightColor(cSurface) ? "#2B2520" : cSurface)
        : "#F7F5FF"
    readonly property color cHandMinute: isLightColor(cAccent)
        ? Qt.darker(cAccent, 1.75)
        : (isLightColor(cAccent2) ? cAccent2 : "#FFD6E6")
    readonly property color cDot: Qt.alpha(cHandHour, 0.28)
    readonly property color cHubRing: isLightColor(cAccent) ? cAccent : Qt.lighter(cSurface, 1.2)

    property real hourAngle: 0
    property real minuteAngle: 0
    property bool animateHands: false

    function syncTime() {
        const now = new Date()
        const mins = now.getMinutes() + now.getSeconds() / 60.0
        const hrs = (now.getHours() % 12) + mins / 60.0
        const nextMin = mins * 6.0
        const nextHr = hrs * 30.0
        // Suppress backward spin when crossing 359° -> 0°
        animateHands = (Math.abs(nextMin - minuteAngle) < 180) && (Math.abs(nextHr - hourAngle) < 180)
        hourAngle = nextHr
        minuteAngle = nextMin
    }

    Timer {
        interval: 15000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.syncTime()
    }

    Component.onCompleted: syncTime()

    fullRepresentation: Item {
        id: clockRoot
        Layout.preferredWidth: 240
        Layout.preferredHeight: 240
        Layout.minimumWidth: 140
        Layout.minimumHeight: 140
        implicitWidth: 240
        implicitHeight: 240

        readonly property real dialSize: Math.min(width, height)

        Item {
            id: dial
            width: clockRoot.dialSize
            height: clockRoot.dialSize
            anchors.centerIn: parent

            // Pure 2D Canvas 12-lobe scalloped flower/cookie face (zero shaders)
            Canvas {
                id: scallopCanvas
                anchors.fill: parent
                antialiasing: true
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                Component.onCompleted: requestPaint()
                Connections {
                    target: root
                    function onCAccentChanged() { scallopCanvas.requestPaint() }
                    function onCBorderChanged() { scallopCanvas.requestPaint() }
                    function onCSurfaceChanged() { scallopCanvas.requestPaint() }
                    function onSurfaceModeChanged() { scallopCanvas.requestPaint() }
                }
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    const cx = width / 2.0
                    const cy = height / 2.0
                    const R = Math.min(width, height) * 0.47
                    const steps = 360

                    ctx.beginPath()
                    for (let i = 0; i <= steps; i++) {
                        const theta = (i / steps) * Math.PI * 2.0
                        const r = R * (0.91 + 0.09 * Math.cos(12.0 * theta))
                        const x = cx + r * Math.cos(theta)
                        const y = cy + r * Math.sin(theta)
                        if (i === 0) ctx.moveTo(x, y)
                        else ctx.lineTo(x, y)
                    }
                    ctx.closePath()
                    ctx.fillStyle = root.cAccent.toString()
                    ctx.fill()

                    if (root.rimAlpha > 0.01 && root.surfaceMode !== "transparent") {
                        ctx.lineWidth = 1.5
                        ctx.strokeStyle = root.cBorder.toString()
                        ctx.stroke()
                    }

                    // 12 subtle hour index dots inside the scallops
                    const dotR = R * 0.75
                    const dotSize = Math.max(2.0, R * 0.032)
                    ctx.fillStyle = root.cDot.toString()
                    for (let h = 0; h < 12; h++) {
                        const a = (h / 12.0) * Math.PI * 2.0 - Math.PI / 2.0
                        const dx = cx + dotR * Math.cos(a)
                        const dy = cy + dotR * Math.sin(a)
                        ctx.beginPath()
                        ctx.arc(dx, dy, (h % 3 === 0) ? dotSize * 1.35 : dotSize, 0, Math.PI * 2.0)
                        ctx.fill()
                    }
                }
            }

            // Thick rounded-cap Hour Hand
            Item {
                anchors.centerIn: parent
                width: dial.width
                height: dial.height
                rotation: root.hourAngle
                Behavior on rotation {
                    enabled: root.animateHands
                    NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
                }

                Rectangle {
                    readonly property real handW: Math.max(10, Math.round(dial.width * 0.072))
                    readonly property real handH: Math.round(dial.height * 0.25)
                    width: handW
                    height: handH
                    radius: handW / 2.0
                    color: root.cHandHour
                    x: (parent.width - width) / 2.0
                    y: parent.height / 2.0 - height + handW / 2.0
                }
            }

            // Contrasting rounded-cap Minute Hand
            Item {
                anchors.centerIn: parent
                width: dial.width
                height: dial.height
                rotation: root.minuteAngle
                Behavior on rotation {
                    enabled: root.animateHands
                    NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
                }

                Rectangle {
                    readonly property real handW: Math.max(8, Math.round(dial.width * 0.050))
                    readonly property real handH: Math.round(dial.height * 0.35)
                    width: handW
                    height: handH
                    radius: handW / 2.0
                    color: root.cHandMinute
                    x: (parent.width - width) / 2.0
                    y: parent.height / 2.0 - height + handW / 2.0
                }
            }

            // Center hub pin
            Rectangle {
                anchors.centerIn: parent
                readonly property real sz: Math.max(14, Math.round(dial.width * 0.095))
                width: sz
                height: sz
                radius: sz / 2.0
                color: root.cHandHour
                border.width: Math.max(2, Math.round(sz * 0.22))
                border.color: root.cHubRing
            }
        }
    }
}
