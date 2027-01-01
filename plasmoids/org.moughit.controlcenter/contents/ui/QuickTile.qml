import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: tile

    property string iconName: ""
    property string title: ""
    property string subtitle: ""
    property bool active: false
    property string actionIcon: ""

    property color activeColor: Kirigami.Theme.highlightColor
    property color activeHoverColor: Qt.lighter(Kirigami.Theme.highlightColor, 1.08)
    property color inactiveColor: "#262646"
    property color inactiveHoverColor: "#32325A"
    property color borderColor: "#383861"
    property color fgOnActive: "#1E1E38"
    property color textColor: "#ECEBFF"
    property color subtextColor: "#A8A4CC"

    signal clicked()
    signal actionClicked()

    implicitHeight: 54
    implicitWidth: 170

    readonly property color fgPrimary: active ? fgOnActive : textColor
    readonly property color fgSecondary: active ? Qt.alpha(fgOnActive, 0.78) : subtextColor

    // Toggle squash transform (pure geometry, zero shaders)
    onActiveChanged: squashAnim.restart()

    SequentialAnimation {
        id: squashAnim
        ParallelAnimation {
            NumberAnimation { target: tileScale; property: "xScale"; to: 1.06; duration: 75; easing.type: Easing.OutCubic }
            NumberAnimation { target: tileScale; property: "yScale"; to: 0.94; duration: 75; easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            NumberAnimation { target: tileScale; property: "xScale"; to: 1.0; duration: 170; easing.type: Easing.OutBack }
            NumberAnimation { target: tileScale; property: "yScale"; to: 1.0; duration: 170; easing.type: Easing.OutBack }
        }
    }

    transform: Scale {
        id: tileScale
        origin.x: tile.width / 2
        origin.y: tile.height / 2
        xScale: mainMa.pressed ? 0.97 : 1.0
        yScale: mainMa.pressed ? 0.95 : 1.0
    }

    Rectangle {
        anchors.fill: parent
        radius: 18
        color: tile.active
            ? (mainMa.containsMouse ? tile.activeHoverColor : tile.activeColor)
            : (mainMa.containsMouse ? tile.inactiveHoverColor : tile.inactiveColor)
        border.width: 1
        border.color: tile.active ? "transparent" : tile.borderColor

        Behavior on color { ColorAnimation { duration: 130 } }
    }

    MouseArea {
        id: mainMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: tile.actionIcon.length > 0 ? 6 : 12
        spacing: 9

        Kirigami.Icon {
            source: tile.iconName
            Layout.preferredWidth: 18
            Layout.preferredHeight: 18
            isMask: true
            color: tile.fgPrimary
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Text {
                Layout.fillWidth: true
                text: tile.title
                color: tile.fgPrimary
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: tile.subtitle.length > 0
                text: tile.subtitle
                color: tile.fgSecondary
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }

        Rectangle {
            visible: tile.actionIcon.length > 0
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            radius: 14
            color: tile.active
                ? Qt.rgba(11 / 255, 13 / 255, 18 / 255, actMa.containsMouse ? 0.24 : 0.12)
                : Qt.rgba(205 / 255, 214 / 255, 244 / 255, actMa.containsMouse ? 0.18 : 0.08)

            Kirigami.Icon {
                anchors.centerIn: parent
                source: tile.actionIcon
                width: 14
                height: 14
                isMask: true
                color: tile.fgPrimary
            }

            MouseArea {
                id: actMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tile.actionClicked()
            }
        }
    }
}
