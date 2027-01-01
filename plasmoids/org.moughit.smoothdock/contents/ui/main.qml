import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as P5Support
import org.kde.taskmanager as TaskManager
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property bool isVertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property bool isLeftEdge: Plasmoid.location === PlasmaCore.Types.LeftEdge
    readonly property int baseIconSize: Plasmoid.configuration.iconSize || 48
    readonly property int slotSize: baseIconSize + 12
    readonly property int slotSpacing: 6
    readonly property int stride: slotSize + slotSpacing
    readonly property int dockThickness: baseIconSize + 16
    readonly property bool magEnabled: Plasmoid.configuration.magnificationEnabled !== false
    readonly property bool bounceEnabled: Plasmoid.configuration.bounceEnabled !== false
    readonly property color accentCol: Plasmoid.configuration.accentColor || "#B8B4F2"
    readonly property color secondaryAccentCol: Plasmoid.configuration.secondaryAccent || "#F2B8D0"
    readonly property color surfaceCol: Plasmoid.configuration.surfaceColor || "#1E1E38"
    readonly property bool showPylonLauncher: false
    readonly property bool showSeparator: Plasmoid.configuration.showSeparator !== false
    readonly property string indicatorStyle: Plasmoid.configuration.indicatorStyle || "pill"
    readonly property bool hoverHighlight: Plasmoid.configuration.hoverHighlight === true
    readonly property int sepGap: 14
    readonly property bool hasUnpinnedWindows: root.showSeparator
        && tasksModel.launcherList.length > 0
        && tasksModel.count > tasksModel.launcherList.length

    property real pointerPos: -1000
    property bool pointerInside: false
    property bool syncReady: false

    readonly property int testIdx: (Plasmoid.configuration.testHoverIndex !== undefined)
        ? Plasmoid.configuration.testHoverIndex
        : -1
    readonly property bool waveActive: magEnabled && (pointerInside || testIdx >= 0)
    readonly property real activePos: testIdx >= 0
        ? (testIdx * stride + slotSize / 2)
        : pointerPos

    TaskManager.VirtualDesktopInfo { id: vdInfo }
    TaskManager.ActivityInfo { id: actInfo }

    TaskManager.TasksModel {
        id: tasksModel
        launcherList: Plasmoid.configuration.launchers
        groupMode: TaskManager.TasksModel.GroupApplications
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: false
        launchInPlace: true
        filterByVirtualDesktop: true
        virtualDesktop: vdInfo.currentDesktop
        filterByActivity: true
        activity: actInfo.currentActivity
        filterByScreen: false

        onLauncherListChanged: {
            if (root.syncReady) {
                Plasmoid.configuration.launchers = tasksModel.launcherList
                Plasmoid.configuration.writeConfig()
            }
        }
    }

    Component.onCompleted: syncReadyTimer.start()

    Timer {
        id: syncReadyTimer
        interval: 800
        repeat: false
        onTriggered: root.syncReady = true
    }

    fullRepresentation: Item {
        id: dockRoot
        clip: false
        readonly property real rawMainExtent: Math.max(
            80,
            (root.isVertical ? dockGrid.implicitHeight : dockGrid.implicitWidth) + 14
        )
        property real morphExtent: rawMainExtent
        Behavior on morphExtent {
            NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
        }
        onRawMainExtentChanged: morphExtent = rawMainExtent

        Layout.preferredWidth: root.isVertical ? root.dockThickness : Math.round(morphExtent)
        Layout.minimumWidth: root.isVertical ? root.dockThickness : Math.round(morphExtent)
        Layout.preferredHeight: root.isVertical ? Math.round(morphExtent) : root.dockThickness
        Layout.minimumHeight: root.isVertical ? Math.round(morphExtent) : root.dockThickness
        Layout.alignment: root.isVertical
            ? (root.isLeftEdge ? (Qt.AlignLeft | Qt.AlignVCenter) : (Qt.AlignRight | Qt.AlignVCenter))
            : (Qt.AlignBottom | Qt.AlignHCenter)

        implicitWidth: Layout.preferredWidth
        implicitHeight: Layout.preferredHeight

        Grid {
            id: dockGrid
            anchors.centerIn: parent
            columns: root.isVertical ? 1 : Math.max(1, taskRepeater.count)
            spacing: root.slotSpacing
            clip: false

            move: Transition {
                NumberAnimation { properties: "x,y"; duration: 210; easing.type: Easing.OutCubic }
            }
            add: Transition {
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
                    NumberAnimation { property: "scale"; from: 0.72; to: 1.0; duration: 220; easing.type: Easing.OutBack }
                }
            }

            HoverHandler {
                id: dockHover
                onHoveredChanged: {
                    root.pointerInside = hovered
                    if (hovered) {
                        root.pointerPos = root.isVertical ? point.position.y : point.position.x
                    }
                }
                onPointChanged: {
                    if (hovered) {
                        root.pointerPos = root.isVertical ? point.position.y : point.position.x
                    }
                }
            }

            Repeater {
                id: taskRepeater
                model: tasksModel

                delegate: Item {
                    id: delegateItem
                    required property int index
                    required property var model

                    readonly property bool showLeadingSep: root.hasUnpinnedWindows
                        && delegateItem.index === tasksModel.launcherList.length
                    readonly property int leadingPad: delegateItem.showLeadingSep ? root.sepGap : 0

                    width: root.isVertical ? root.dockThickness : (root.slotSize + leadingPad)
                    height: root.isVertical ? (root.slotSize + leadingPad) : root.dockThickness
                    clip: false

                    readonly property real centerPos: root.isVertical
                        ? (y + leadingPad + (height - leadingPad) / 2)
                        : (x + leadingPad + (width - leadingPad) / 2)
                    readonly property real dist: Math.abs(root.activePos - centerPos) / root.stride
                    readonly property real hoverFactor: (root.waveActive && dist < 2.1)
                        ? 0.5 * (1 + Math.cos(Math.PI * dist / 2.1))
                        : 0
                    readonly property real targetScale: 1.0 + 0.32 * hoverFactor
                    readonly property real targetLift: -13.0 * hoverFactor

                    property real animScale: targetScale
                    property real animLift: targetLift
                    property real pressSquish: ma.pressed ? 0.90 : 1.0
                    property real bounceOffset: 0
                    property bool wasWindow: !!model.IsWindow

                    z: Math.round(hoverFactor * 100)

                    // Subtle vertical divider — ONLY visible when at least one unpinned running app exists
                    Rectangle {
                        visible: delegateItem.showLeadingSep
                        color: Qt.alpha(root.accentCol, 0.34)
                        radius: 1
                        width: root.isVertical ? Math.round(root.baseIconSize * 0.56) : 2
                        height: root.isVertical ? 2 : Math.round(root.baseIconSize * 0.56)
                        x: root.isVertical ? Math.round((parent.width - width) / 2) : Math.round((root.sepGap - root.slotSpacing) / 2)
                        y: root.isVertical ? Math.round((root.sepGap - root.slotSpacing) / 2) : Math.round((parent.height - height) / 2)
                    }

                    // Optional expressive tonal hover backing (material-expressive)
                    Rectangle {
                        visible: root.hoverHighlight && (ma.containsMouse || delegateItem.hoverFactor > 0.25)
                        width: root.baseIconSize + 10
                        height: root.baseIconSize + 10
                        radius: 16
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.horizontalCenterOffset: root.isVertical ? 0 : Math.round(delegateItem.leadingPad / 2)
                        anchors.verticalCenter: root.isVertical ? parent.verticalCenter : undefined
                        anchors.verticalCenterOffset: root.isVertical ? Math.round(delegateItem.leadingPad / 2) : 0
                        anchors.bottom: root.isVertical ? undefined : parent.bottom
                        anchors.bottomMargin: root.isVertical ? 0 : 5
                        color: Qt.alpha(root.accentCol, 0.18)
                        border.width: 1
                        border.color: Qt.alpha(root.accentCol, 0.28)
                        opacity: ma.containsMouse ? 1.0 : Math.min(0.8, delegateItem.hoverFactor)
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                    }

                    Behavior on animScale {
                        NumberAnimation { duration: 155; easing.type: Easing.OutCubic }
                    }
                    Behavior on animLift {
                        NumberAnimation { duration: 155; easing.type: Easing.OutCubic }
                    }
                    Behavior on pressSquish {
                        NumberAnimation { duration: 85; easing.type: Easing.OutQuad }
                    }

                    readonly property bool isWin: !!model.IsWindow
                    onIsWinChanged: {
                        if (!wasWindow && isWin && launchBounce.running) {
                            launchBounce.stop()
                            bounceOffset = 0
                        }
                        wasWindow = isWin
                    }

                    SequentialAnimation {
                        id: launchBounce
                        loops: 2
                        NumberAnimation { target: delegateItem; property: "bounceOffset"; to: -13; duration: 130; easing.type: Easing.OutQuad }
                        NumberAnimation { target: delegateItem; property: "bounceOffset"; to: 0; duration: 155; easing.type: Easing.InQuad }
                        NumberAnimation { target: delegateItem; property: "bounceOffset"; to: -6; duration: 95; easing.type: Easing.OutQuad }
                        NumberAnimation { target: delegateItem; property: "bounceOffset"; to: 0; duration: 115; easing.type: Easing.InQuad }
                    }

                    Item {
                        id: iconContainer
                        width: root.baseIconSize
                        height: root.baseIconSize
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.horizontalCenterOffset: root.isVertical ? 0 : Math.round(delegateItem.leadingPad / 2)
                        anchors.verticalCenter: root.isVertical ? parent.verticalCenter : undefined
                        anchors.verticalCenterOffset: root.isVertical ? Math.round(delegateItem.leadingPad / 2) : 0
                        anchors.bottom: root.isVertical ? undefined : parent.bottom
                        anchors.bottomMargin: root.isVertical ? 0 : 10
                        clip: false

                        readonly property real liftDir: (root.isVertical && root.isLeftEdge) ? -1 : 1

                        transform: [
                            Scale {
                                origin.x: root.isVertical
                                    ? (root.isLeftEdge ? 0 : iconContainer.width)
                                    : (iconContainer.width / 2)
                                origin.y: root.isVertical
                                    ? (iconContainer.height / 2)
                                    : iconContainer.height
                                xScale: delegateItem.animScale * delegateItem.pressSquish
                                yScale: delegateItem.animScale * delegateItem.pressSquish
                            },
                            Translate {
                                x: root.isVertical ? (delegateItem.animLift + delegateItem.bounceOffset) * iconContainer.liftDir : 0
                                y: root.isVertical ? 0 : (delegateItem.animLift + delegateItem.bounceOffset)
                            }
                        ]

                        Kirigami.Icon {
                            anchors.fill: parent
                            source: delegateItem.model.decoration
                            smooth: true
                        }

                        Rectangle {
                            visible: !!delegateItem.model.HasAudioStream
                            width: 16
                            height: 16
                            radius: 8
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.topMargin: -2
                            anchors.rightMargin: -2
                            color: Qt.rgba(15 / 255, 16 / 255, 22 / 255, 0.92)
                            border.width: 1
                            border.color: Qt.rgba(205 / 255, 214 / 255, 244 / 255, 0.25)

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 10
                                height: 10
                                source: delegateItem.model.IsAudioStreamMuted
                                    ? "audio-volume-muted-symbolic"
                                    : "audio-volume-high-symbolic"
                                isMask: true
                                color: "#cdd6f4"
                            }
                        }
                    }

                    // Running / Active Indicator (pill | dot | bar)
                    Rectangle {
                        id: indicator
                        readonly property bool activeWin: !!delegateItem.model.IsActive
                        readonly property int indLong: root.indicatorStyle === "bar"
                            ? (activeWin ? 22 : 8)
                            : (root.indicatorStyle === "dot" ? (activeWin ? 5 : 4) : (activeWin ? 18 : 6))
                        readonly property int indShort: root.indicatorStyle === "bar"
                            ? 5
                            : (root.indicatorStyle === "dot" ? (activeWin ? 5 : 4) : 4)
                        anchors.horizontalCenter: root.isVertical ? undefined : parent.horizontalCenter
                        anchors.horizontalCenterOffset: root.isVertical ? 0 : Math.round(delegateItem.leadingPad / 2)
                        anchors.bottom: root.isVertical ? undefined : parent.bottom
                        anchors.bottomMargin: root.isVertical ? 0 : (root.indicatorStyle === "bar" ? 2 : 3)
                        anchors.verticalCenter: root.isVertical ? parent.verticalCenter : undefined
                        anchors.verticalCenterOffset: root.isVertical ? Math.round(delegateItem.leadingPad / 2) : 0
                        anchors.left: (root.isVertical && root.isLeftEdge) ? parent.left : undefined
                        anchors.right: (root.isVertical && !root.isLeftEdge) ? parent.right : undefined
                        anchors.leftMargin: (root.isVertical && root.isLeftEdge) ? 2 : 0
                        anchors.rightMargin: (root.isVertical && !root.isLeftEdge) ? 2 : 0
                        width: root.isVertical ? indShort : indLong
                        height: root.isVertical ? indLong : indShort
                        radius: root.indicatorStyle === "dot" ? 1 : (root.indicatorStyle === "bar" ? 3 : 2)
                        visible: !!delegateItem.model.IsWindow
                        color: !!delegateItem.model.IsDemandingAttention
                            ? "#fab387"
                            : (activeWin ? root.accentCol : Qt.rgba(205 / 255, 214 / 255, 244 / 255, 0.65))

                        Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        id: ma
                        anchors.fill: parent
                        anchors.leftMargin: root.isVertical ? 0 : delegateItem.leadingPad
                        anchors.topMargin: root.isVertical ? delegateItem.leadingPad : 0
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        onClicked: function (mouse) {
                            const idx = tasksModel.makeModelIndex(delegateItem.index)
                            if (mouse.button === Qt.MiddleButton) {
                                tasksModel.requestNewInstance(idx)
                                if (root.bounceEnabled) launchBounce.restart()
                            } else if (mouse.button === Qt.RightButton) {
                                ctxMenu.popup()
                            } else {
                                if (!delegateItem.model.IsWindow) {
                                    tasksModel.requestActivate(idx)
                                    if (root.bounceEnabled) launchBounce.restart()
                                } else if (delegateItem.model.IsActive && !delegateItem.model.IsGroupParent) {
                                    tasksModel.requestToggleMinimized(idx)
                                } else {
                                    tasksModel.requestActivate(idx)
                                }
                            }
                        }
                    }

                    PC3.ToolTip {
                        text: delegateItem.model.display || delegateItem.model.AppName || ""
                        visible: ma.containsMouse && text.length > 0
                        delay: 350
                    }

                    PC3.Menu {
                        id: ctxMenu
                        PC3.MenuItem {
                            text: "New Window"
                            icon.name: "window-new"
                            onTriggered: {
                                tasksModel.requestNewInstance(tasksModel.makeModelIndex(delegateItem.index))
                                if (root.bounceEnabled) launchBounce.restart()
                            }
                        }
                        PC3.MenuItem {
                            text: delegateItem.model.IsLauncher ? "Unpin from Dock" : "Pin to Dock"
                            icon.name: delegateItem.model.IsLauncher ? "window-unpin" : "pin"
                            onTriggered: {
                                const url = delegateItem.model.LauncherUrlWithoutIcon
                                if (!url) return
                                if (delegateItem.model.IsLauncher) {
                                    tasksModel.requestRemoveLauncher(url)
                                } else {
                                    tasksModel.requestAddLauncher(url)
                                }
                            }
                        }
                        PC3.MenuSeparator { visible: !!delegateItem.model.IsWindow }
                        PC3.MenuItem {
                            visible: !!delegateItem.model.IsWindow
                            text: "Minimize"
                            icon.name: "window-minimize"
                            onTriggered: tasksModel.requestToggleMinimized(tasksModel.makeModelIndex(delegateItem.index))
                        }
                        PC3.MenuItem {
                            visible: !!delegateItem.model.IsWindow
                            text: "Close"
                            icon.name: "window-close"
                            onTriggered: tasksModel.requestClose(tasksModel.makeModelIndex(delegateItem.index))
                        }
                    }
                }
            }
        }
    }
}
