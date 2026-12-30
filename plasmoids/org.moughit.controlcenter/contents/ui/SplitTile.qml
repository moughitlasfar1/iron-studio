import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: tile

    property string iconName: ""
    property string title: ""
    property string subtitle: ""
    property bool active: false

    property color activeColor: Kirigami.Theme.highlightColor
    property color activeHoverColor: Qt.lighter(Kirigami.Theme.highlightColor, 1.08)
    property color inactiveColor: "#151821"
    property color inactiveHoverColor: "#1c202c"
    property color fgOnActive: "#0b0d12"
    property color textColor: "#cdd6f4"
    property color subtextColor: "#9aa3bd"

    signal toggleClicked()
    signal expandClicked()

    implicitHeight: 62
    implicitWidth: 170

    readonly property color fgPrimary: active ? fgOnActive : textColor
    readonly property color fgSecondary: active ? Qt.rgba(11 / 255, 13 / 255, 18 / 255, 0.78) : subtextColor

    // Outer pill surface
    Rectangle {
        anchors.fill: parent
        radius: 20
        color: tile.active
            ? (rightMa.containsMouse || leftMa.containsMouse ? tile.activeHoverColor : tile.activeColor)
            : (rightMa.containsMouse || leftMa.containsMouse ? tile.inactiveHoverColor : tile.inactiveColor)
        border.width: 1
        border.color: tile.active ? "transparent" : Qt.rgba(205 / 255, 214 / 255, 244 / 255, 0.08)

        Behavior on color { ColorAnimation { duration: 130 } }
    }

    // Left icon button — strictly toggles ON/OFF (non-overlapping sibling MouseArea)
    Rectangle {
        id: leftBtn
        width: 48
        height: 48
        radius: 14
        anchors.left: parent.left
        anchors.leftMargin: 7
        anchors.verticalCenter: parent.verticalCenter
        color: tile.active
            ? Qt.rgba(11 / 255, 13 / 255, 18 / 255, leftMa.containsMouse ? 0.22 : 0.12)
            : Qt.rgba(205 / 255, 214 / 255, 244 / 255, leftMa.containsMouse ? 0.16 : 0.07)

        Behavior on color { ColorAnimation { duration: 120 } }

        Kirigami.Icon {
            anchors.centerIn: parent
            source: tile.iconName
            width: 20
            height: 20
            isMask: true
            color: tile.fgPrimary
        }

        MouseArea {
            id: leftMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.toggleClicked()
        }
    }

    // Right text area — strictly expands inline list (non-overlapping sibling MouseArea)
    Item {
        id: rightArea
        anchors.left: leftBtn.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 9
            anchors.rightMargin: 10
            spacing: 2

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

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
                    text: tile.subtitle
                    color: tile.fgSecondary
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }

            Kirigami.Icon {
                source: "go-next-symbolic"
                Layout.preferredWidth: 14
                Layout.preferredHeight: 14
                isMask: true
                color: tile.fgPrimary
                opacity: rightMa.containsMouse ? 0.95 : 0.55
            }
        }

        MouseArea {
            id: rightMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.expandClicked()
        }
    }
}
