import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Services.Pipewire
import "."

Scope {
    id: root

    property int cpuUsage: 0
    property int memUsage: 0
    property var lastCpuIdle: 0
    property var lastCpuTotal: 0
    property var battery: 0
    property bool batteryWarning: false
    property int brightnessRaw: parseInt(brightnessFile.text()) || 0
    property int maxBrightnessRaw: parseInt(maxBrightnessFile.text()) || 1
    property int brightness: maxBrightnessRaw > 0 ? Math.round(100 * brightnessRaw / maxBrightnessRaw) : 0
    property string fontFamily: Theme.font
    property int fontSize: 14

    // Tweak these to taste
    property real bgOpacity: 0.92
    property int pillHeight: 34       // keep equal to pillHeight in notifications.qml
    property int gap: 6               // keep equal to gaps_out in your Hyprland config
    property int edgeMargin: gap

    // Rounded, outlined capsule
    component Cap: Rectangle {
        id: cap
        default property alias content: row.data
        implicitWidth: row.implicitWidth + 24
        height: root.pillHeight
        radius: 12
        color: Qt.alpha(Theme.ink, root.bgOpacity)
        border.width: 2
        border.color: Theme.line
        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 10
        }
    }
    component Stat: Text {
        color: Theme.stat
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
        font.bold: true
    }
    component Sep: Rectangle {
        implicitWidth: 1
        implicitHeight: 14
        color: Theme.faint
    }
    // five-segment analog meter
    component Meter: Row {
        id: meter
        property real value: 0
        property color tone: Theme.accent
        spacing: 2
        Repeater {
            model: 5
            Rectangle {
                required property int index
                width: 3
                height: 12
                radius: 1
                color: meter.value > index * 20 + 8 ? meter.tone : Theme.faint
            }
        }
    }

    FileView {
        id: statFile
        path: "/proc/stat"
    }
    FileView {
        id: memFile
        path: "/proc/meminfo"
    }
    FileView {
        id: batFile
        path: "/sys/class/power_supply/BAT0/capacity"
    }
    FileView {
        id: brightnessFile
        watchChanges: true
        onFileChanged: reload()
    }
    FileView {
        id: maxBrightnessFile
    }

    SystemClock {
        id: sysClock
        precision: SystemClock.Minutes
    }

    function updateCpu() {
        statFile.reload();
        var line = statFile.text().split("\n")[0];
        var p = line.trim().split(/\s+/);
        var idle = parseInt(p[4]) + parseInt(p[5]);
        var total = p.slice(1, 8).reduce((a, b) => a + parseInt(b), 0);
        if (lastCpuTotal > 0) {
            cpuUsage = Math.round(100 * (1 - (idle - lastCpuIdle) / (total - lastCpuTotal)));
        }
        lastCpuTotal = total;
        lastCpuIdle = idle;
    }
    function updateMem() {
        memFile.reload();
        var lines = memFile.text().split("\n");
        var vals = {};
        for (var i = 0; i < lines.length; i++) {
            var m = lines[i].match(/^(\w+):\s+(\d+)/);
            if (m)
                vals[m[1]] = parseInt(m[2]);
            if (vals["MemTotal"] !== undefined && vals["MemAvailable"] !== undefined)
                break;
        }
        var total = vals["MemTotal"] || 1;
        var avail = vals["MemAvailable"] || 0;
        memUsage = Math.round(100 * (total - avail) / total);
    }
    function updateBattery() {
        batFile.reload();
        var val = parseInt(batFile.text().trim());
        battery = val;
        if (battery > 15)
            batteryWarning = false;
        if (battery < 15 && !batteryWarning) {
            notifyProc.running = true;
            batteryWarning = true;
        }
    }

    Process {
        id: notifyProc
        command: ["notify-send", "Battery Warning", "Battery below 15%"]
    }
    Process {
        id: backlightDetector
        command: ["sh", "-c", "ls /sys/class/backlight/ | grep amdgpu | head -n1"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                var name = text.trim();
                if (name) {
                    brightnessFile.path = "/sys/class/backlight/" + name + "/brightness";
                    maxBrightnessFile.path = "/sys/class/backlight/" + name + "/max_brightness";
                }
            }
        }
    }
    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: updateBattery()
    }
    Timer {
        interval: 10000
        running: true
        repeat: true
        onTriggered: {
            updateCpu();
            updateMem();
        }
    }
    Component.onCompleted: {
        updateCpu();
        updateMem();
        updateBattery();
    }

    // ---------- one bar window per target screen ----------
    // Monitor names to show the bar on, e.g. ["DP-1"] (see: hyprctl monitors | grep Monitor).
    // Leave empty to keep the old behaviour: the 3rd screen, or the first one if there are fewer.
    // Because this is a Variants, the bar is destroyed and recreated automatically whenever
    // monitors are unplugged, re-ordered, or woken up after sleep.
    property var barScreenNames: []
    readonly property var barScreens: {
        const all = Quickshell.screens;
        if (barScreenNames.length > 0)
            return all.filter(s => barScreenNames.includes(s.name));
        return [all[2] ?? all[0]].filter(s => s);
    }

    Variants {
        model: root.barScreens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            WlrLayershell.namespace: "quickshell-bar"

            anchors.top: true
            anchors.left: true
            anchors.right: true
            implicitHeight: root.pillHeight + root.gap
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: root.pillHeight + root.gap
            color: "transparent"

    Item {
        anchors.fill: parent
        anchors.topMargin: root.gap

        // Left: workspaces
        Cap {
            anchors.left: parent.left
            anchors.leftMargin: root.edgeMargin
            anchors.top: parent.top

            Repeater {
                model: 9
                Rectangle {
                    id: wsBox
                    property var wsObj: Hyprland.workspaces.values.find(w => w.id === index + 1)
                    property bool isActive: Hyprland.focusedWorkspace?.id === (index + 1)
                    implicitWidth: isActive ? 34 : 24
                    implicitHeight: 24
                    radius: 7
                    color: isActive ? Theme.accent : "transparent"
                    border.width: (wsObj && !isActive) ? 1 : 0
                    border.color: Theme.dim
                    Behavior on implicitWidth {
                        NumberAnimation {
                            duration: 150
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: 150
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: index + 1
                        color: wsBox.isActive ? Theme.ink : (wsBox.wsObj ? Theme.paper : Theme.dim)
                        font.family: root.fontFamily
                        font.pixelSize: root.fontSize
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: Hyprland.dispatch(`hl.dsp.focus({ workspace = ${index + 1} })`)
                    }
                }
            }
        }

        // Center: clock
        Cap {
            id: clockCap
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top

            Rectangle {
                implicitWidth: dayText.implicitWidth + 14
                implicitHeight: 22
                radius: 6
                color: Theme.accent
                Text {
                    id: dayText
                    anchors.centerIn: parent
                    text: Qt.formatDateTime(sysClock.date, "ddd").toUpperCase()
                    color: Theme.ink
                    font.family: root.fontFamily
                    font.pixelSize: root.fontSize - 2
                    font.bold: true
                    font.letterSpacing: 1
                }
            }
            Stat {
                text: Qt.formatDateTime(sysClock.date, "MMM d").toUpperCase()
                color: Theme.dim
            }
            Sep {}
            Stat {
                text: Qt.formatDateTime(sysClock.date, "hh:mm AP")
            }
            // blinking "REC" dot
            Rectangle {
                Layout.preferredWidth: 7
                Layout.preferredHeight: 7
                radius: 3.5
                color: Theme.accent
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    NumberAnimation {
                        to: 0.15
                        duration: 800
                    }
                    NumberAnimation {
                        to: 1
                        duration: 800
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: clockCap
            onClicked: ShellState.controlOpen = !ShellState.controlOpen
        }

        // Right: system stats
        Cap {
            anchors.right: parent.right
            anchors.rightMargin: root.edgeMargin
            anchors.top: parent.top

            Stat {
                PwObjectTracker {
                    objects: [Pipewire.defaultAudioSource]
                }
                text: Pipewire.defaultAudioSource?.audio?.muted ? "\uf131" : "\uf130"
            }
            Sep {}
            Stat {
                text: "\uf2db " + root.cpuUsage + "%"
            }
            Meter {
                value: root.cpuUsage
            }
            Sep {}
            Stat {
                text: "\uefc5 " + root.memUsage + "%"
            }
            Meter {
                value: root.memUsage
            }
            Sep {}
            Stat {
                PwObjectTracker {
                    objects: [Pipewire.defaultAudioSink]
                }
                property int volume: Math.round((Pipewire.defaultAudioSink?.audio?.volume ?? 0) * 100)
                text: (Pipewire.defaultAudioSink?.audio?.muted ? "󰖁 " : volume > 65 ? "󰕾 " : volume > 35 ? "󰖀 " : "󰕿 ") + volume + "%"
            }
            Sep {}
            Stat {
                text: (root.brightness <= 33 ? "󰃞 " : root.brightness <= 66 ? "󰃟 " : "󰃠 ") + root.brightness + "%"
            }
            Sep {}
            Stat {
                text: (root.battery >= 80 ? "\uf240" : root.battery >= 60 ? "\uf241" : root.battery >= 40 ? "\uf242" : root.battery >= 15 ? "\uf243" : "\uf244") + " " + root.battery + "%"
                color: root.battery < 15 ? Theme.danger : Theme.stat
            }
            Meter {
                value: root.battery
                tone: root.battery < 15 ? Theme.danger : Theme.accent
            }
        }
    }
        }
    }
}
