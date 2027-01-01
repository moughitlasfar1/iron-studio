import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    activationTogglesExpanded: false
    preferredRepresentation: fullRepresentation
    compactRepresentation: null

    property Item buttonItem: null
    property var popupWin: null
    property double _lastToggleMs: 0
    readonly property bool popupOpen: !!(root.popupWin && root.popupWin.visible)

    readonly property string cfgActiveView: Plasmoid.configuration.activeView || ""
    onCfgActiveViewChanged: {
        if (cfgActiveView === "open") root.openPopup()
        else if (cfgActiveView === "close") root.closePopup()
    }

    function isLightCol(c) {
        return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) > 0.58
    }

    readonly property string fontFam: Plasmoid.configuration.fontFamily || "Inter"
    readonly property int cardRadius: Math.max(20, Math.min(28, Plasmoid.configuration.cornerRadius || 24))
    readonly property color cBg: Plasmoid.configuration.surfaceColor || "#1E1E38"
    readonly property color cElevated: Plasmoid.configuration.surfaceElevated || "#262646"
    readonly property color cCard: Qt.alpha(cElevated, 0.98)
    readonly property color cRim: Plasmoid.configuration.rimColor || "#383861"
    readonly property color cAccent: Plasmoid.configuration.accentColor || "#B8B4F2"
    readonly property color cAccent2: Plasmoid.configuration.secondaryAccent || "#F2B8D0"
    readonly property color cOnAccent: isLightCol(cAccent) ? "#1E1E38" : "#FFFFFF"
    readonly property color cText: Plasmoid.configuration.textColor || "#ECEBFF"
    readonly property color cMuted: Plasmoid.configuration.mutedColor || "#A8A4CC"
    readonly property color cHover: isLightCol(cBg) ? Qt.darker(cElevated, 1.07) : Qt.lighter(cElevated, 1.24)

    property date now: new Date()
    property int viewYear: now.getFullYear()
    property int viewMonth: now.getMonth() // 0..11
    property date selectedDate: new Date(now.getFullYear(), now.getMonth(), now.getDate())
    // "days" | "months" | "years"
    property string calMode: "days"
    property int yearPageStart: Math.floor(now.getFullYear() / 12) * 12
    property var allEvents: []

    readonly property var monthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]
    readonly property var shortMonths: [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    ]
    readonly property var weekDays: ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]

    function isoKey(d) {
        const y = d.getFullYear()
        const m = String(d.getMonth() + 1).padStart(2, "0")
        const day = String(d.getDate()).padStart(2, "0")
        return y + "-" + m + "-" + day
    }

    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear()
            && a.getMonth() === b.getMonth()
            && a.getDate() === b.getDate()
    }

    function eventsForIso(key) {
        const res = []
        for (let i = 0; i < allEvents.length; i++) {
            const ev = allEvents[i]
            if (ev && String(ev.date || "") === key) res.push(ev)
        }
        return res
    }

    readonly property var selectedEvents: eventsForIso(isoKey(selectedDate))

    readonly property var upcomingEvents: {
        const selKey = isoKey(selectedDate)
        const future = allEvents.filter(ev => ev && String(ev.date || "") >= selKey)
        future.sort((a, b) => String(a.date + " " + (a.time || "")).localeCompare(String(b.date + " " + (b.time || ""))))
        return future.slice(0, 2)
    }

    readonly property var calendarCells: {
        const first = new Date(viewYear, viewMonth, 1)
        const jsDow = first.getDay() // 0=Sun..6=Sat
        const monOffset = (jsDow + 6) % 7
        const start = new Date(viewYear, viewMonth, 1 - monOffset)
        const cells = []
        const today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
        for (let i = 0; i < 42; i++) {
            const d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i)
            const key = isoKey(d)
            cells.push({
                date: d,
                day: d.getDate(),
                inMonth: d.getMonth() === viewMonth && d.getFullYear() === viewYear,
                isToday: sameDay(d, today),
                isSelected: sameDay(d, selectedDate),
                hasEvents: eventsForIso(key).length > 0,
                iso: key
            })
        }
        return cells
    }

    function jumpToday() {
        const t = new Date()
        now = t
        viewYear = t.getFullYear()
        viewMonth = t.getMonth()
        yearPageStart = Math.floor(viewYear / 12) * 12
        selectedDate = new Date(t.getFullYear(), t.getMonth(), t.getDate())
        calMode = "days"
    }

    function stepMonth(delta) {
        if (calMode === "days") {
            const d = new Date(viewYear, viewMonth + delta, 1)
            viewYear = d.getFullYear()
            viewMonth = d.getMonth()
        } else if (calMode === "months") {
            viewYear += delta
        } else {
            yearPageStart += delta * 12
        }
    }

    P5Support.DataSource {
        id: evSrc
        engine: "executable"
        onNewData: function(source, data) {
            evSrc.disconnectSource(source)
            const out = (data && data.stdout !== undefined) ? String(data.stdout).trim() : ""
            if (out.length > 0) {
                try {
                    const parsed = JSON.parse(out)
                    if (Array.isArray(parsed)) root.allEvents = parsed
                } catch (e) {}
            } else {
                root.allEvents = []
            }
        }
    }

    function loadEvents() {
        evSrc.connectSource("cat \"$HOME/.cache/moughit-calendar/events.json\" 2>/dev/null || echo '[]'")
    }

    Timer {
        interval: root.popupOpen ? 1000 : 15000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    function ensurePopupWindow() {
        if (!root.popupWin && popupWinComponent.status === Component.Ready) {
            root.popupWin = popupWinComponent.createObject(root, {
                visualParent: root.buttonItem || root
            })
        }
        return root.popupWin
    }

    function openPopup() {
        const win = root.ensurePopupWindow()
        if (!win) return
        if (root.buttonItem) win.visualParent = root.buttonItem
        jumpToday()
        loadEvents()
        win.visible = true
        win.requestActivate()
    }

    function closePopup() {
        if (root.popupWin) root.popupWin.visible = false
    }

    function togglePopup() {
        const t = Date.now()
        if (t - root._lastToggleMs < 180) return
        root._lastToggleMs = t
        const win = root.ensurePopupWindow()
        if (!win) return
        if (win.visible) root.closePopup()
        else root.openPopup()
    }

    Connections {
        target: Plasmoid
        function onActivated() {
            root.togglePopup()
        }
    }

    Timer {
        id: warmupTimer
        interval: 1000
        repeat: false
        running: true
        onTriggered: root.ensurePopupWindow()
    }

    Component.onDestruction: {
        if (root.popupWin) {
            root.popupWin.visible = false
            root.popupWin.destroy()
            root.popupWin = null
        }
    }

    toolTipMainText: Qt.formatDate(root.now, "dddd, d MMMM yyyy")
    toolTipSubText: Qt.formatTime(root.now, "HH:mm") + " · Click to open calendar"

    // Compact top-bar pill label: HH:mm · ddd d MMM (tabular numerals, never clips)
    fullRepresentation: Item {
        id: compactRoot
        implicitWidth: Math.ceil(clockLabel.implicitWidth + 14)
        Layout.minimumWidth: implicitWidth
        Layout.preferredWidth: implicitWidth
        Layout.fillHeight: true

        Component.onCompleted: {
            root.buttonItem = compactRoot
            if (root.popupWin) root.popupWin.visualParent = compactRoot
        }
        Component.onDestruction: {
            if (root.buttonItem === compactRoot) root.buttonItem = null
        }

        Text {
            id: clockLabel
            anchors.centerIn: parent
            text: Qt.formatTime(root.now, "HH:mm") + "  ·  " + Qt.formatDate(root.now, "ddd d MMM")
            color: root.cText
            font.family: root.fontFam
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.togglePopup()
        }
    }

    // Borderless Floating Google Calendar / Material 3 Expressive Dialog (zero outer square frame)
    Component {
        id: popupWinComponent

        PlasmaCore.Dialog {
            id: popupWin
            visible: false
            location: PlasmaCore.Types.TopEdge
            type: PlasmaCore.Dialog.Normal
            backgroundHints: PlasmaCore.Dialog.NoBackground
            hideOnWindowDeactivate: true
            flags: Qt.WindowStaysOnTopHint

            mainItem: Item {
                id: fullRoot
                readonly property int targetHeight: Math.min(580, Math.max(360, Math.ceil(mainCol.implicitHeight + 36)))
                implicitWidth: 364
                implicitHeight: targetHeight
                width: 364
                height: targetHeight
                focus: true

                Keys.onEscapePressed: root.closePopup()

                Rectangle {
                    anchors.fill: parent
                    radius: root.cardRadius
                    color: root.cCard
                    border.width: 1
                    border.color: root.cRim
                    clip: true

                    ColumnLayout {
                        id: mainCol
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                anchors.margins: 18
                spacing: 14

                // Header: Month/Year mode switch + Today pill + < > circular buttons
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.preferredHeight: 34
                        Layout.preferredWidth: titleTxt.implicitWidth + 24
                        radius: 17
                        color: hdrMa.containsMouse ? root.cHover : "transparent"
                        Behavior on color { ColorAnimation { duration: 110 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                id: titleTxt
                                text: root.calMode === "days"
                                    ? (root.monthNames[root.viewMonth] + " " + root.viewYear)
                                    : (root.calMode === "months"
                                        ? String(root.viewYear)
                                        : (root.yearPageStart + " – " + (root.yearPageStart + 11)))
                                color: root.cText
                                font.family: root.fontFam
                                font.pixelSize: 15
                                font.weight: Font.Bold
                                font.features: ({ "tnum": 1 })
                            }
                            Kirigami.Icon {
                                source: root.calMode === "days" ? "go-down-symbolic" : "go-up-symbolic"
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                isMask: true
                                color: root.cMuted
                            }
                        }

                        MouseArea {
                            id: hdrMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.calMode === "days") root.calMode = "months"
                                else if (root.calMode === "months") root.calMode = "years"
                                else root.calMode = "days"
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: 58
                        radius: 15
                        color: tdMa.containsMouse ? Qt.alpha(root.cAccent, 0.24) : Qt.alpha(root.cAccent, 0.14)
                        border.width: 1
                        border.color: Qt.alpha(root.cAccent, 0.35)
                        Text {
                            anchors.centerIn: parent
                            text: "Today"
                            color: root.cAccent
                            font.family: root.fontFam
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: tdMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.jumpToday()
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 15
                        color: pvMa.containsMouse ? root.cHover : root.cBg
                        border.width: 1
                        border.color: root.cRim
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: "go-previous-symbolic"
                            width: 14; height: 14
                            isMask: true; color: root.cText
                        }
                        MouseArea {
                            id: pvMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.stepMonth(-1)
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 15
                        color: nxMa.containsMouse ? root.cHover : root.cBg
                        border.width: 1
                        border.color: root.cRim
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: "go-next-symbolic"
                            width: 14; height: 14
                            isMask: true; color: root.cText
                        }
                        MouseArea {
                            id: nxMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.stepMonth(1)
                        }
                    }
                }

                // === DAYS VIEW ===
                ColumnLayout {
                    visible: root.calMode === "days"
                    Layout.fillWidth: true
                    spacing: 6

                    // Weekday labels
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 7
                        columnSpacing: 2
                        Repeater {
                            model: root.weekDays
                            Text {
                                required property string modelData
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData
                                color: root.cMuted
                                font.family: root.fontFam
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                font.letterSpacing: 0.6
                            }
                        }
                    }

                    // 6x7 date cells with circular M3 active-day pill
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 7
                        columnSpacing: 2
                        rowSpacing: 4

                        Repeater {
                            model: root.calendarCells
                            Item {
                                id: dayCell
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 38

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 34
                                    height: 34
                                    radius: 17
                                    color: modelData.isToday
                                        ? root.cAccent
                                        : (modelData.isSelected
                                            ? Qt.alpha(root.cAccent, 0.20)
                                            : (dMa.containsMouse ? root.cHover : "transparent"))
                                    border.width: (!modelData.isToday && modelData.isSelected) ? 1.5 : 0
                                    border.color: root.cAccent
                                    Behavior on color { ColorAnimation { duration: 100 } }

                                    Text {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: modelData.hasEvents ? -2 : 0
                                        text: modelData.day
                                        color: modelData.isToday
                                            ? root.cOnAccent
                                            : (modelData.inMonth ? root.cText : Qt.alpha(root.cMuted, 0.42))
                                        font.family: root.fontFam
                                        font.pixelSize: 12
                                        font.weight: (modelData.isToday || modelData.isSelected) ? Font.Bold : Font.Medium
                                        font.features: ({ "tnum": 1 })
                                    }

                                    Rectangle {
                                        visible: modelData.hasEvents
                                        width: 4
                                        height: 4
                                        radius: 2
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 4
                                        color: modelData.isToday ? root.cOnAccent : root.cAccent2
                                    }
                                }

                                MouseArea {
                                    id: dMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.selectedDate = modelData.date
                                        if (!modelData.inMonth) {
                                            root.viewYear = modelData.date.getFullYear()
                                            root.viewMonth = modelData.date.getMonth()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // === MONTHS VIEW ===
                GridLayout {
                    visible: root.calMode === "months"
                    Layout.fillWidth: true
                    columns: 3
                    columnSpacing: 8
                    rowSpacing: 8
                    Repeater {
                        model: root.shortMonths
                        Rectangle {
                            required property int index
                            required property string modelData
                            readonly property bool isCur: index === root.now.getMonth() && root.viewYear === root.now.getFullYear()
                            readonly property bool isSel: index === root.viewMonth
                            Layout.fillWidth: true
                            Layout.preferredHeight: 46
                            radius: 16
                            color: isCur ? root.cAccent
                                : (isSel ? Qt.alpha(root.cAccent, 0.18) : (mMa.containsMouse ? root.cHover : root.cBg))
                            border.width: 1
                            border.color: (isCur || isSel) ? root.cAccent : root.cRim
                            Text {
                                anchors.centerIn: parent
                                text: modelData
                                color: isCur ? root.cOnAccent : root.cText
                                font.family: root.fontFam
                                font.pixelSize: 13
                                font.weight: (isCur || isSel) ? Font.Bold : Font.Medium
                            }
                            MouseArea {
                                id: mMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.viewMonth = index
                                    root.calMode = "days"
                                }
                            }
                        }
                    }
                }

                // === YEARS VIEW ===
                GridLayout {
                    visible: root.calMode === "years"
                    Layout.fillWidth: true
                    columns: 3
                    columnSpacing: 8
                    rowSpacing: 8
                    Repeater {
                        model: 12
                        Rectangle {
                            required property int index
                            readonly property int yr: root.yearPageStart + index
                            readonly property bool isCur: yr === root.now.getFullYear()
                            readonly property bool isSel: yr === root.viewYear
                            Layout.fillWidth: true
                            Layout.preferredHeight: 46
                            radius: 16
                            color: isCur ? root.cAccent
                                : (isSel ? Qt.alpha(root.cAccent, 0.18) : (yMa.containsMouse ? root.cHover : root.cBg))
                            border.width: 1
                            border.color: (isCur || isSel) ? root.cAccent : root.cRim
                            Text {
                                anchors.centerIn: parent
                                text: yr
                                color: isCur ? root.cOnAccent : root.cText
                                font.family: root.fontFam
                                font.pixelSize: 13
                                font.weight: (isCur || isSel) ? Font.Bold : Font.Medium
                                font.features: ({ "tnum": 1 })
                            }
                            MouseArea {
                                id: yMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.viewYear = yr
                                    root.calMode = "months"
                                }
                            }
                        }
                    }
                }

                // === COMPACT TODAY / UPCOMING STRIP (Ecosystem sync-ready: ~/.cache/moughit-calendar/events.json) ===
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: evCol.implicitHeight + 20
                    radius: 18
                    color: root.cBg
                    border.width: 1
                    border.color: root.cRim

                    ColumnLayout {
                        id: evCol
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 12
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: Qt.formatDate(root.selectedDate, "dddd, d MMM")
                                color: root.cText
                                font.family: root.fontFam
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }
                            Rectangle {
                                Layout.preferredHeight: 20
                                Layout.preferredWidth: badgeTxt.implicitWidth + 14
                                radius: 10
                                color: Qt.alpha(root.cAccent2, 0.18)
                                Text {
                                    id: badgeTxt
                                    anchors.centerIn: parent
                                    text: root.selectedEvents.length > 0
                                        ? (root.selectedEvents.length + " event" + (root.selectedEvents.length === 1 ? "" : "s"))
                                        : "Schedule"
                                    color: root.cAccent2
                                    font.family: root.fontFam
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        Text {
                            visible: root.selectedEvents.length === 0 && root.upcomingEvents.length === 0
                            text: "No events scheduled"
                            color: root.cMuted
                            font.family: root.fontFam
                            font.pixelSize: 12
                        }

                        Repeater {
                            model: root.selectedEvents.length > 0 ? root.selectedEvents : root.upcomingEvents
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    width: 4
                                    height: 22
                                    radius: 2
                                    color: root.cAccent
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        Layout.fillWidth: true
                                        text: String(modelData.title || "Event")
                                        color: root.cText
                                        font.family: root.fontFam
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: (root.selectedEvents.length === 0 ? (modelData.date + " · ") : "")
                                            + String(modelData.time || "All day")
                                        color: root.cMuted
                                        font.family: root.fontFam
                                        font.pixelSize: 11
                                        font.features: ({ "tnum": 1 })
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
}
}
