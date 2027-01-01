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
    property color trackColor: "#262646"
    property color fillColor: Kirigami.Theme.highlightColor
    property color fgOnFill: "#1E1E38"
    property color textColor: "#ECEBFF"
    property color borderColor: "#383861"

    signal moved(real newValue)
    signal iconClicked()

    implicitHeight: 44
    implicitWidth: 280

    readonly property real fraction: {
        const span = Math.max(0.0001, to - from)
        return Math.max(0, Math.min(1, (value - from) / span))
    }
    readonly property bool dragging: trackMa.pressed
    readonly property real handleW: 4
    readonly property real gap: 5
    readonly property real pad: 2
    readonly property real usable: Math.max(1, width - handleW - pad * 2)
    readonly property real handleX: Math.max(pad, Math.min(width - pad - handleW, pad + usable * fraction))
    readonly property real leftW: Math.max(0, handleX - gap)
    readonly property real rightX: Math.min(width, handleX + handleW + gap)
    readonly property real rightW: Math.max(0, width - rightX)
    readonly property bool iconOnFill: rightW < 40

    property real _lastDragX: -1
    property real tiltAngle: 0

    function updateFromX(mx) {
        if (_lastDragX >= 0 && trackMa.pressed) {
            const dx = mx - _lastDragX
            tiltAngle = Math.max(-12, Math.min(12, dx * 0.95))
        }
        _lastDragX = mx
        const f = Math.max(0, Math.min(1, (mx - pad - handleW / 2) / usable))
        control.moved(from + f * (to - from))
    }

    Behavior on tiltAngle {
        NumberAnimation {
            duration: trackMa.pressed ? 85 : 220
            easing.type: trackMa.pressed ? Easing.OutCubic : Easing.OutBack
        }
    }

    // Left active solid pastel pill (rounded outer left 16px, inner 6px)
    Rectangle {
        id: activeTrack
        visible: control.leftW > 4
        x: 0
        y: 0
        width: control.leftW
        height: parent.height
        topLeftRadius: 16
        bottomLeftRadius: 16
        topRightRadius: 6
        bottomRightRadius: 6
        color: control.fillColor
        opacity: control.muted ? 0.42 : 1.0

        Behavior on width {
            enabled: !trackMa.pressed
            NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
        }
        Behavior on opacity {
            NumberAnimation { duration: 120 }
        }
    }

    // Right dark rounded inactive track (inner 6px, outer right 16px)
    Rectangle {
        id: inactiveTrack
        visible: control.rightW > 4
        x: control.rightX
        y: 0
        width: control.rightW
        height: parent.height
        topLeftRadius: 6
        bottomLeftRadius: 6
        topRightRadius: 16
        bottomRightRadius: 16
        color: control.trackColor
        border.width: 1
        border.color: control.borderColor

        Behavior on x {
            enabled: !trackMa.pressed
            NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
        }
        Behavior on width {
            enabled: !trackMa.pressed
            NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
        }
    }

    // Crisp thin vertical rounded handle bar separated by 5px gaps
    Rectangle {
        id: handleBar
        x: control.handleX
        width: control.handleW
        height: parent.height - 2
        y: 1
        radius: 2
        color: control.muted ? control.textColor : control.fillColor
        opacity: control.muted ? 0.65 : 1.0

        Behavior on x {
            enabled: !trackMa.pressed
            NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
        }
    }

    // Icon cleanly nested inside right end (shifts to active fill color when dragged near 100%)
    Item {
        id: iconBtn
        width: 34
        height: 34
        anchors.verticalCenter: parent.verticalCenter
        x: control.iconOnFill ? Math.max(8, activeTrack.width - width - 8) : (control.width - width - 5)
        z: 3

        Rectangle {
            anchors.centerIn: parent
            width: 30
            height: 30
            radius: 15
            color: (control.iconClickable && iconMa.containsMouse)
                ? Qt.alpha(control.iconOnFill ? control.fgOnFill : control.textColor, 0.16)
                : "transparent"
        }

        Kirigami.Icon {
            anchors.centerIn: parent
            source: control.iconName
            width: 18
            height: 18
            isMask: true
            color: control.iconOnFill ? control.fgOnFill : control.textColor
            opacity: 0.92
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

    // Hover percentage label positioned cleanly on opposite side of icon
    Text {
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        z: 2
        visible: activeTrack.width > 54 && (trackMa.containsMouse || iconMa.containsMouse) && !trackMa.pressed
        text: control.muted ? "Muted" : Math.round(control.fraction * 100) + "%"
        font.pixelSize: 11
        font.weight: Font.Bold
        font.features: ({ "tnum": 1 })
        color: control.fgOnFill
        opacity: 0.88
    }

    // Velocity-tilting floating readout pill (pure transform, zero shaders)
    Rectangle {
        id: dragTip
        z: 10
        visible: opacity > 0.01
        opacity: trackMa.pressed ? 1.0 : 0.0
        width: dragTipLbl.implicitWidth + 16
        height: 24
        radius: 12
        color: control.fillColor
        border.width: 1
        border.color: Qt.alpha(control.fgOnFill, 0.18)
        x: Math.max(0, Math.min(control.width - width, control.handleX + control.handleW / 2 - width / 2))
        y: -30
        transformOrigin: Item.Bottom
        rotation: control.tiltAngle
        scale: trackMa.pressed ? 1.0 : 0.85

        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }

        Text {
            id: dragTipLbl
            anchors.centerIn: parent
            text: control.muted ? "Muted" : Math.round(control.fraction * 100) + "%"
            color: control.fgOnFill
            font.pixelSize: 11
            font.weight: Font.Bold
            font.features: ({ "tnum": 1 })
        }
    }

    // Drag / click interaction area across the track
    MouseArea {
        id: trackMa
        anchors.fill: parent
        z: 2
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: function (mouse) {
            control._lastDragX = mouse.x
            control.updateFromX(mouse.x)
        }
        onPositionChanged: function (mouse) { if (pressed) control.updateFromX(mouse.x) }
        onReleased: {
            control._lastDragX = -1
            control.tiltAngle = 0
        }
        onCanceled: {
            control._lastDragX = -1
            control.tiltAngle = 0
        }
    }

    WheelHandler {
        onWheel: function (event) {
            const step = (control.to - control.from) * 0.04
            const delta = event.angleDelta.y > 0 ? step : -step
            const nv = Math.max(control.from, Math.min(control.to, control.value + delta))
            control.moved(nv)
        }
    }
}
