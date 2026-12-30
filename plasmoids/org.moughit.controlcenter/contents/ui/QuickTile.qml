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
    property color inactiveColor: "#151821"
    property color inactiveHoverColor: "#1c202c"
    property color fgOnActive: "#0b0d12"
    property color textColor: "#cdd6f4"
    property color subtextColor: "#9aa3bd"

    signal clicked()
    signal actionClicked()

    implicitHeight: 54
    implicitWidth: 170

    readonly property color fgPrimary: active ? fgOnActive : textColor
    readonly property color fgSecondary: active ? Qt.rgba(11 / 255, 13 / 255, 18 / 255, 0.78) : subtextColor

    Rectangle {
        anchors.fill: parent
        radius: 18
        color: tile.active
            ? (mainMa.containsMouse ? tile.activeHoverColor : tile.activeColor)
            : (mainMa.containsMouse ? tile.inactiveHoverColor : tile.inactiveColor)
        border.width: 1
        border.color: tile.active ? "transparent" : Qt.rgba(205 / 255, 214 / 255, 244 / 255, 0.08)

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
