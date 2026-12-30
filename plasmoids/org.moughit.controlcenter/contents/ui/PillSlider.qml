import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: control

    property real from: 0
    property real to: 100
    property real value: 0
    property string iconName: "brightness-high-symbolic"
    property bool iconClickable: false
    property bool muted: false
    property color trackColor: "#151821"
    property color fillColor: Kirigami.Theme.highlightColor
    property color fgOnFill: "#0b0d12"
    property color textColor: "#cdd6f4"

    signal moved(real newValue)
    signal iconClicked()

    implicitHeight: 44
    implicitWidth: 280

    readonly property real fraction: {
        const span = Math.max(0.0001, to - from)
        return Math.max(0, Math.min(1, (value - from) / span))
    }
    readonly property bool dragging: trackMa.pressed
    readonly property real fillWidth: height + (width - height) * fraction

    function updateFromX(mx) {
        const usable = Math.max(1, width - height)
        const f = Math.max(0, Math.min(1, (mx - height / 2) / usable))
        const v = from + f * (to - from)
        control.moved(v)
    }

    // Track pill
    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: control.trackColor
        border.width: 1
        border.color: Qt.rgba(205 / 255, 214 / 255, 244 / 255, 0.08)
        clip: true

        // Active fill pill
        Rectangle {
            id: fill
            height: parent.height
            width: Math.max(parent.height, Math.min(parent.width, control.fillWidth))
            radius: height / 2
            color: control.fillColor
            opacity: control.muted ? 0.42 : 1.0

            Behavior on width {
                enabled: !trackMa.pressed
                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                NumberAnimation { duration: 120 }
            }
        }

        // Right percentage label (visible on hover or drag)
        Text {
            id: pctLabel
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: control.muted ? "Muted" : Math.round(control.fraction * 100) + "%"
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            color: (fill.width > parent.width - 54 && !control.muted) ? control.fgOnFill : control.textColor
            opacity: (trackMa.containsMouse || trackMa.pressed || iconMa.containsMouse) ? 0.92 : 0.0

            Behavior on opacity {
                NumberAnimation { duration: 120 }
            }
        }
    }

    // Drag / click interaction area across the track
    MouseArea {
        id: trackMa
        anchors.fill: parent
        z: 2
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: function (mouse) { control.updateFromX(mouse.x) }
        onPositionChanged: function (mouse) { if (pressed) control.updateFromX(mouse.x) }
    }

    WheelHandler {
        onWheel: function (event) {
            const step = (control.to - control.from) * 0.04
            const delta = event.angleDelta.y > 0 ? step : -step
            const nv = Math.max(control.from, Math.min(control.to, control.value + delta))
            control.moved(nv)
        }
    }

    // Left icon container (independent clickable button when iconClickable is true)
    Item {
        id: iconBtn
        width: control.height
        height: control.height
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        z: 3

        Rectangle {
            anchors.centerIn: parent
            width: 34
            height: 34
            radius: 17
            color: (control.iconClickable && iconMa.containsMouse)
                ? Qt.rgba(11 / 255, 13 / 255, 18 / 255, 0.16)
                : "transparent"
        }

        Kirigami.Icon {
            anchors.centerIn: parent
            source: control.iconName
            width: 20
            height: 20
            isMask: true
            color: control.fgOnFill
        }

        MouseArea {
            id: iconMa
            anchors.fill: parent
            enabled: control.iconClickable
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: control.iconClicked()
        }
    }
}
