import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "."

Scope {
    id: root
    property bool open: false
    property string query: ""

    property string fontFamily: Theme.font
    property int fontSize: 15

    property var usage: ({})
    readonly property string usagePath: Quickshell.env("HOME") + "/.local/state/quickshell-launcher/usage.json"

    Process {
        id: loadUsage
        running: true
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null || echo '{}'", "sh", root.usagePath]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.usage = JSON.parse(text);
                } catch (e) {}
            }
        }
    }
    Process {
        id: saveUsage
    }

    function freq(e) {
        const u = usage[e.id];
        if (!u)
            return 0;
        const days = (Date.now() - u.last) / 86400000;
        return u.count * (days < 1 ? 4 : days < 7 ? 2 : days < 30 ? 1 : 0.5);
    }

    function record(e) {
        const u = Object.assign({}, usage);
        const prev = u[e.id] ?? {
            count: 0,
            last: 0
        };
        u[e.id] = {
            count: prev.count + 1,
            last: Date.now()
        };
        usage = u;
        saveUsage.command = ["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf %s "$2" > "$1"', "sh", usagePath, JSON.stringify(u)];
        saveUsage.running = true;
    }

    function fuzzy(h, q) {
        let hi = 0, last = -2, s = 0;
        for (let i = 0; i < q.length; i++) {
            const j = h.indexOf(q[i], hi);
            if (j < 0)
                return -1;
            s += (j === last + 1) ? 5 : 1;
            last = j;
            hi = j + 1;
        }
        return s;
    }

    readonly property var results: {
        const q = query.trim().toLowerCase();
        const apps = DesktopEntries.applications.values.filter(e => !e.noDisplay);

        if (q === "")
            return apps.sort((a, b) => (freq(b) - freq(a)) || a.name.localeCompare(b.name));

        const out = [];
        for (const e of apps) {
            const n = e.name.toLowerCase();
            let s = -1;
            if (n === q)
                s = 1000;
            else if (n.startsWith(q))
                s = 800 - n.length;
            else if (n.includes(q))
                s = 600 - n.indexOf(q);
            else {
                const f = fuzzy(n, q);
                if (f >= 0)
                    s = 300 + f;
                else {
                    const extra = ((e.genericName || "") + " " + (e.comment || "") + " " + (e.keywords || []).join(" ")).toLowerCase();
                    if (extra.includes(q))
                        s = 100;
                }
            }
            if (s >= 0)
                out.push({
                    e: e,
                    s: s + Math.min(120, freq(e) * 12)
                });
        }
        out.sort((a, b) => b.s - a.s);
        return out.map(x => x.e);
    }

    function launch(entry) {
        if (!entry)
            return;
        entry.execute();
        record(entry);
        root.open = false;
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void {
            root.open = !root.open;
        }
        function show(): void {
            root.open = true;
        }
        function hide(): void {
            root.open = false;
        }
    }

    component KeyCap: Rectangle {
        property string label: ""
        implicitWidth: keyText.implicitWidth + 14
        implicitHeight: 20
        radius: 5
        color: "transparent"
        border.width: 1
        border.color: Theme.line
        Text {
            id: keyText
            anchors.centerIn: parent
            text: parent.label
            color: Theme.paper
            font.family: root.fontFamily
            font.pixelSize: 11
            font.bold: true
        }
    }

    PanelWindow {
        id: win
        visible: root.open
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-launcher"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        onVisibleChanged: {
            if (visible) {
                input.text = "";
                root.query = "";
                list.currentIndex = 0;
                input.forceActiveFocus();
                enter.restart();
            }
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Theme.ink, 0.6)
            opacity: panel.p
            MouseArea {
                anchors.fill: parent
                onClicked: root.open = false
            }
        }

        ZPanel {
            id: panel
            property real p: 0
            width: Math.min(780, win.width - 80)
            height: Math.min(620, win.height - 80)
            anchors.centerIn: parent
            radius: 20
            opacity: p
            transform: Scale {
                origin.x: panel.width / 2
                origin.y: panel.height / 2
                xScale: 0.92 + 0.08 * panel.p
                yScale: 0.04 + 0.96 * panel.p
            }

            NumberAnimation {
                id: enter
                target: panel
                property: "p"
                from: 0
                to: 1
                duration: 240
                easing.type: Easing.OutCubic
            }

            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 30
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        implicitWidth: 10
                        implicitHeight: 10
                        radius: 5
                        color: Theme.accent
                    }
                    Rectangle {
                        implicitWidth: 10
                        implicitHeight: 10
                        radius: 5
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.line
                    }
                    Rectangle {
                        implicitWidth: 10
                        implicitHeight: 10
                        radius: 5
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.line
                    }
                    Text {
                        Layout.leftMargin: 6
                        text: "// APPLICATION INDEX"
                        color: Theme.dim
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        font.letterSpacing: 1
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    ZTag {
                        solid: true
                        tone: Theme.accent
                        text: (root.results.length > 0 ? list.currentIndex + 1 : 0) + " / " + root.results.length
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "LAUNCH"
                        color: Theme.paper
                        font.family: root.fontFamily
                        font.pixelSize: 44
                        font.bold: true
                        font.letterSpacing: 2
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    ZDots {
                        cols: 14
                        rows: 5
                        cell: 7
                        tone: Theme.accent
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    radius: 12
                    color: Qt.alpha(Theme.paper, 0.06)
                    border.width: 2
                    border.color: input.activeFocus ? Theme.accent : Theme.line

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 12
                        spacing: 10
                        Text {
                            text: ">_"
                            color: Theme.accent
                            font.family: root.fontFamily
                            font.pixelSize: root.fontSize + 1
                            font.bold: true
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: input.text === ""
                                text: "SEARCH APPS..."
                                color: Theme.dim
                                font.family: root.fontFamily
                                font.pixelSize: root.fontSize
                                font.bold: true
                                font.letterSpacing: 1
                            }
                            TextInput {
                                id: input
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.paper
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.ink
                                font.family: root.fontFamily
                                font.pixelSize: root.fontSize + 1
                                font.bold: true
                                clip: true

                                onTextChanged: {
                                    root.query = text;
                                    list.currentIndex = 0;
                                }

                                Keys.onPressed: event => {
                                    const ctrl = event.modifiers & Qt.ControlModifier;
                                    if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J))) {
                                        list.incrementCurrentIndex();
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K))) {
                                        list.decrementCurrentIndex();
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        root.launch(root.results[list.currentIndex]);
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Escape) {
                                        root.open = false;
                                        event.accepted = true;
                                    }
                                }
                            }
                        }
                        ZTag {
                            text: "ESC"
                            tone: Theme.dim
                            size: 10
                        }
                    }
                }

                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.topMargin: 4
                    clip: true
                    spacing: 4
                    keyNavigationWraps: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: ScriptModel {
                        values: root.results
                    }
                    onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool sel: ListView.isCurrentItem
                        readonly property bool fav: root.query === "" && root.freq(modelData) >= 3

                        width: list.width
                        height: 46

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: row.sel ? Theme.accent : "transparent"
                            Behavior on color {
                                ColorAnimation {
                                    duration: 100
                                }
                            }
                        }
                        Rectangle {
                            visible: !row.sel
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            height: 1
                            color: Theme.faint
                        }

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: 14
                                rightMargin: 14
                            }
                            spacing: 12
                            Text {
                                Layout.preferredWidth: 22
                                text: String(row.index + 1).padStart(2, "0")
                                color: row.sel ? Qt.alpha(Theme.ink, 0.55) : Theme.dim
                                font.family: root.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                            }
                            Image {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
                                sourceSize.width: 56
                                sourceSize.height: 56
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                            }
                            Text {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                text: row.modelData.name
                                color: row.sel ? Theme.ink : Theme.paper
                                font.family: root.fontFamily
                                font.pixelSize: root.fontSize + 1
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: row.fav
                                text: "\uf005"
                                color: row.sel ? Theme.ink : Theme.accent
                                font.family: root.fontFamily
                                font.pixelSize: root.fontSize - 3
                            }
                            Text {
                                Layout.maximumWidth: 200
                                visible: text !== "" && !row.sel
                                text: row.modelData.comment ?? ""
                                color: Theme.dim
                                font.family: root.fontFamily
                                font.pixelSize: root.fontSize - 4
                                elide: Text.ElideRight
                            }
                            ZTag {
                                visible: row.sel
                                text: "ENTER"
                                tone: Theme.ink
                                size: 10
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onPositionChanged: list.currentIndex = row.index
                            onClicked: root.launch(row.modelData)
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        visible: root.results.length === 0
                        spacing: 6
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "NO SIGNAL"
                            color: Theme.accent
                            font.family: root.fontFamily
                            font.pixelSize: 26
                            font.bold: true
                            font.letterSpacing: 3
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "no matching application"
                            color: Theme.dim
                            font.family: root.fontFamily
                            font.pixelSize: 12
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16
                    Repeater {
                        model: [
                            {
                                k: "\u2191\u2193",
                                v: "SELECT"
                            },
                            {
                                k: "ENTER",
                                v: "LAUNCH"
                            },
                            {
                                k: "ESC",
                                v: "CLOSE"
                            }
                        ]
                        Row {
                            required property var modelData
                            spacing: 6
                            KeyCap {
                                label: parent.modelData.k
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: parent.modelData.v
                                color: Theme.dim
                                font.family: root.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                font.letterSpacing: 1
                            }
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    ZCode {
                        tone: Theme.dim
                        implicitWidth: 70
                        implicitHeight: 16
                    }
                    ZStripes {
                        implicitWidth: 70
                        implicitHeight: 12
                        stripe: Theme.accent
                    }
                }
            }
        }
    }
}
