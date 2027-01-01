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
    property color inactiveColor: "#262646"
    property color inactiveHoverColor: "#32325A"
    property color borderColor: "#383861"
    property color fgOnActive: "#1E1E38"
    property color textColor: "#ECEBFF"
    property color subtextColor: "#A8A4CC"

    signal toggleClicked()
    signal expandClicked()

    implicitHeight: 62
    implicitWidth: 170

    readonly property color fgPrimary: active ? fgOnActive : textColor
    readonly property color fgSecondary: active ? Qt.alpha(fgOnActive, 0.78) : subtextColor

    // Toggle squash transform (pure geometry, zero shaders)
    onActiveChanged: splitSquashAnim.restart()

    SequentialAnimation {
        id: splitSquashAnim
        ParallelAnimation {
            NumberAnimation { target: splitScale; property: "xScale"; to: 1.05; duration: 75; easing.type: Easing.OutCubic }
            NumberAnimation { target: splitScale; property: "yScale"; to: 0.94; duration: 75; easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            NumberAnimation { target: splitScale; property: "xScale"; to: 1.0; duration: 170; easing.type: Easing.OutBack }
            NumberAnimation { target: splitScale; property: "yScale"; to: 1.0; duration: 170; easing.type: Easing.OutBack }
        }
    }

    transform: Scale {
        id: splitScale
        origin.x: tile.width / 2
        origin.y: tile.height / 2
    }

    // Outer rounded pill surface
    Rectangle {
        anchors.fill: parent
        radius: 22
        color: tile.active
            ? (rightMa.containsMouse || leftMa.containsMouse ? tile.activeHoverColor : tile.activeColor)
            : (rightMa.containsMouse || leftMa.containsMouse ? tile.inactiveHoverColor : tile.inactiveColor)
        border.width: 1
        border.color: tile.active ? "transparent" : tile.borderColor

        Behavior on color { ColorAnimation { duration: 130 } }
    }

    // Left circular icon badge — strictly toggles ON/OFF
    Rectangle {
        id: leftBtn
        width: 44
        height: 44
        radius: 22
        anchors.left: parent.left
        anchors.leftMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        color: tile.active
            ? Qt.alpha(tile.fgOnActive, leftMa.containsMouse ? 0.22 : 0.14)
            : Qt.alpha(tile.textColor, leftMa.containsMouse ? 0.16 : 0.08)

        Behavior on color { ColorAnimation { duration: 120 } }

        Kirigami.Icon {
            anchors.centerIn: parent
            source: tile.iconName
            width: 19
            height: 19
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

    // Right text area — strictly expands inline list
    Item {
        id: rightArea
        anchors.left: leftBtn.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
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
                Layout.preferredWidth: 13
                Layout.preferredHeight: 13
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
