import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import QtQuick.Controls
import "."

Scope {
    id: root
    property string fontFamily: Theme.font
    property int fontSize: 15
    property int maxPopups: 5
    property int historyLimit: 50

    property real bgOpacity: 0.95
    property int pillHeight: 34
    property int gap: 6
    property int topOffset: pillHeight + gap * 2

    property var blockedApps: []
    property var noActionApps: ["arch-update", "pacman", "checkupdates"]

    function appMatches(list, n) {
        const a = (n.appName || "").toLowerCase();
        return list.some(s => a.includes(s));
    }

    function toneFor(urgency) {
        if (urgency == NotificationUrgency.Critical)
            return Theme.danger;
        if (urgency == NotificationUrgency.Low)
            return Theme.dim;
        return Theme.accent;
    }

    component Sep: Rectangle {
        implicitWidth: 1
        implicitHeight: 12
        color: Theme.faint
    }
    component Marker: Rectangle {
        property color tone: Theme.accent
        implicitWidth: 9
        implicitHeight: 9
        radius: 3
        color: tone
    }
    component Chip: Rectangle {
        id: chip
        property string label: ""
        property color accent: Theme.accent
        property bool active: false
        signal clicked

        readonly property bool lit: active || chipArea.containsMouse

        implicitWidth: chipText.implicitWidth + 22
        implicitHeight: 26
        radius: height / 2
        color: lit ? accent : "transparent"
        border.width: 1
        border.color: lit ? accent : Theme.line
        Behavior on color {
            ColorAnimation {
                duration: 120
            }
        }

        Text {
            id: chipText
            anchors.centerIn: parent
            text: chip.label
            font.family: root.fontFamily
            font.pixelSize: root.fontSize - 3
            font.bold: true
            font.letterSpacing: 1
            color: chip.lit ? Theme.ink : Theme.paper
        }
        MouseArea {
            id: chipArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: chip.clicked()
        }
    }

    ListModel {
        id: history
    }

    NotificationServer {
        id: server
        actionsSupported: true
        bodyImagesSupported: true
        imageSupported: true

        onNotification: n => {
            console.log("notif from:", n.appName, "|", n.summary);

            if (root.appMatches(root.blockedApps, n))
                return;

            history.insert(0, {
                summary: n.summary,
                body: n.body,
                appName: n.appName,
                urgency: n.urgency,
                time: Qt.formatDateTime(new Date(), "hh:mm ap")
            });
            while (history.count > root.historyLimit)
                history.remove(history.count - 1);

            const popup = !ShellState.dnd || n.urgency === NotificationUrgency.Critical;
            n.tracked = popup;
        }
    }

    IpcHandler {
        target: "notifications"
        function toggle(): void {
            ShellState.centerOpen = !ShellState.centerOpen;
        }
        function show(): void {
            ShellState.centerOpen = true;
        }
        function hide(): void {
            ShellState.centerOpen = false;
        }
        function toggleDnd(): void {
            ShellState.dnd = !ShellState.dnd;
        }
        function clear(): void {
            history.clear();
            for (const n of server.trackedNotifications.values.slice())
                n.dismiss();
        }
    }

    PanelWindow {
        visible: !ShellState.centerOpen && server.trackedNotifications.values.length > 0
        anchors {
            top: true
            right: true
        }
        margins {
            top: root.topOffset
            right: root.gap
        }
        implicitWidth: 370
        implicitHeight: Math.max(1, column.implicitHeight)
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore

        ColumnLayout {
            id: column
            width: parent.width
            spacing: root.gap

            Repeater {
                model: server.trackedNotifications
                Rectangle {
                    id: card
                    required property var modelData
                    required property int index

                    visible: index < root.maxPopups
                    readonly property bool critical: modelData.urgency == NotificationUrgency.Critical
                    readonly property bool stripActions: root.appMatches(root.noActionApps, modelData)
                    readonly property int actionCount: {
                        if (stripActions)
                            return 0;
                        let c = 0;
                        for (const a of modelData.actions)
                            if (a.identifier !== "default")
                                c++;
                        return c;
                    }
                    readonly property int timeoutMs: {
                        const n = modelData;
                        if (n.expireTimeout > 0)
                            return n.expireTimeout * 1000;
                        if (n.urgency === NotificationUrgency.Critical)
                            return 0;
                        if (actionCount > 0)
                            return 15000;
                        return n.urgency === NotificationUrgency.Low ? 3000 : 6000;
                    }

                    property bool shown: false
                    opacity: shown ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }
                    transform: Translate {
                        x: card.shown ? 0 : 30
                        Behavior on x {
                            NumberAnimation {
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                    Component.onCompleted: shown = true

                    Layout.fillWidth: true
                    Layout.preferredHeight: inner.implicitHeight + 28
                    radius: 14
                    color: Qt.alpha(Theme.ink, root.bgOpacity)
                    border.width: 2
                    border.color: card.critical ? Theme.danger : hover.hovered ? Theme.accent : Qt.alpha(Theme.paper, 0.6)

                    HoverHandler {
                        id: hover
                    }

                    Timer {
                        running: card.timeoutMs > 0 && !hover.hovered
                        interval: card.timeoutMs
                        onTriggered: card.modelData.dismiss()
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: card.modelData.dismiss()
                    }

                    ColumnLayout {
                        id: inner
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            leftMargin: 16
                            rightMargin: 16
                            topMargin: 14
                        }
                        spacing: 7

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            Marker {
                                tone: root.toneFor(card.modelData.urgency)
                            }
                            Text {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                text: card.modelData.summary
                                font.family: root.fontFamily
                                font.pixelSize: root.fontSize
                                color: Theme.paper
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            ZTag {
                                visible: card.modelData.appName !== ""
                                text: (card.modelData.appName || "").toUpperCase().slice(0, 12)
                                tone: Theme.dim
                                size: 10
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 0
                            visible: text !== ""
                            text: card.modelData.body
                            textFormat: Text.StyledText
                            wrapMode: Text.WordWrap
                            maximumLineCount: 3
                            font.family: root.fontFamily
                            font.pixelSize: root.fontSize - 1
                            color: Qt.alpha(Theme.paper, 0.8)
                            elide: Text.ElideRight
                        }
                        RowLayout {
                            visible: card.actionCount > 0
                            Layout.fillWidth: true
                            spacing: 8
                            Repeater {
                                model: card.stripActions ? [] : card.modelData.actions
                                Chip {
                                    id: btn
                                    required property var modelData
                                    visible: modelData.identifier !== "default"
                                    Layout.fillWidth: true
                                    label: modelData.text
                                    onClicked: {
                                        btn.modelData.invoke();
                                        card.modelData.dismiss();
                                    }
                                }
                            }
                        }
                        ZStripes {
                            visible: card.critical
                            Layout.fillWidth: true
                            Layout.preferredHeight: 8
                            stripe: Theme.danger
                        }
                    }
                }
            }
        }
    }

    PanelWindow {
        visible: ShellState.centerOpen
        anchors {
            top: true
            right: true
        }
        Timer {
            id: closeTimer
            interval: 2000
            repeat: false
            onTriggered: ShellState.centerOpen = false
        }
        margins {
            top: root.topOffset
            right: root.gap
        }
        implicitWidth: history.count > 0 ? 400 : 320
        implicitHeight: Math.min(centerCol.implicitHeight + 40, 600)
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore

        ZPanel {
            anchors.fill: parent
            radius: 18
            ticks: false

            ColumnLayout {
                id: centerCol
                anchors.fill: parent
                anchors.margins: 20
                spacing: history.count > 0 ? 10 : 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Marker {
                        tone: Theme.accent
                    }
                    Text {
                        Layout.fillWidth: true
                        leftPadding: 2
                        text: history.count > 0 ? "NOTIFICATIONS" : "ALL CLEAR"
                        color: Theme.paper
                        font.family: root.fontFamily
                        font.pixelSize: root.fontSize
                        font.bold: true
                        font.letterSpacing: 1
                    }
                    Chip {
                        label: (ShellState.dnd ? "\uf1f6" : "\uf0f3") + " DND"
                        accent: ShellState.dnd ? Theme.danger : Theme.accent
                        active: ShellState.dnd
                        onClicked: ShellState.dnd = !ShellState.dnd
                    }
                    Chip {
                        visible: history.count > 0
                        label: "\uf1f8 CLEAR"
                        accent: Theme.danger
                        onClicked: {
                            history.clear();
                            closeTimer.restart();
                        }
                    }
                }

                Rectangle {
                    visible: history.count > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Theme.faint
                }

                ScrollView {
                    id: sv
                    clip: true
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    ColumnLayout {
                        id: cardCol
                        width: sv.availableWidth
                        spacing: root.gap
                        Repeater {
                            model: history
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: content.implicitHeight + 24
                                radius: 10
                                color: Qt.alpha(Theme.paper, 0.05)
                                border.width: model.urgency == NotificationUrgency.Critical ? 2 : 1
                                border.color: model.urgency == NotificationUrgency.Critical ? Theme.danger : Theme.faint

                                ColumnLayout {
                                    id: content
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 10
                                        Marker {
                                            tone: root.toneFor(model.urgency)
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: model.summary
                                            font.family: root.fontFamily
                                            font.pixelSize: root.fontSize
                                            color: Theme.paper
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: model.time
                                            font.family: root.fontFamily
                                            font.pixelSize: root.fontSize - 4
                                            color: Theme.dim
                                        }
                                        Sep {}
                                        Text {
                                            id: closeX
                                            text: "\uf00d"
                                            font.family: root.fontFamily
                                            font.pixelSize: root.fontSize - 3
                                            color: closeArea.containsMouse ? Theme.danger : Theme.dim
                                            MouseArea {
                                                id: closeArea
                                                anchors.fill: parent
                                                anchors.margins: -4
                                                hoverEnabled: true
                                                onClicked: {
                                                    if (history.count <= 1)
                                                        closeTimer.restart();
                                                    history.remove(index);
                                                }
                                            }
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        visible: text !== ""
                                        text: model.body
                                        textFormat: Text.StyledText
                                        font.family: root.fontFamily
                                        font.pixelSize: root.fontSize - 1
                                        color: Qt.alpha(Theme.paper, 0.8)
                                        wrapMode: Text.WordWrap
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        visible: model.appName != ""
                                        text: model.appName.toUpperCase()
                                        font.family: root.fontFamily
                                        font.pixelSize: root.fontSize - 5
                                        font.bold: true
                                        font.letterSpacing: 1
                                        color: Theme.dim
                                        wrapMode: Text.WordWrap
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
