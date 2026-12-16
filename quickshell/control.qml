import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "."

Scope {
    id: root
    property string fontFamily: Theme.font
    property int fontSize: 14

    // Match the bar / notifications
    property int gap: 6
    property int pillHeight: 34
    property int topOffset: pillHeight + gap * 2

    // Weather: leave the location empty to auto-detect by IP, or set e.g. "Atlanta"
    property string weatherLocation: ""
    property bool fahrenheit: true

    SystemClock {
        id: clk
        precision: SystemClock.Minutes
    }

    function kick(p) {
        if (!p.running)
            p.running = true;
    }
    // staged reveal: section i fades and slides in slightly after the one before it
    function stage(i) {
        return Math.max(0, Math.min(1, panel.p * 1.7 - i * 0.14));
    }
    function fmt(s) {
        s = Math.max(0, Math.floor(s || 0));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }
    function wxIcon(desc) {
        const d = (desc || "").toLowerCase();
        if (d.includes("thunder"))
            return "\ue31d";
        if (d.includes("snow") || d.includes("sleet") || d.includes("ice") || d.includes("blizzard"))
            return "\ue31a";
        if (d.includes("rain") || d.includes("drizzle") || d.includes("shower"))
            return "\ue318";
        if (d.includes("fog") || d.includes("mist") || d.includes("haze"))
            return "\ue313";
        if (d.includes("overcast") || d === "cloudy")
            return "\ue312";
        if (d.includes("cloud"))
            return "\ue302";
        if (d.includes("sun") || d.includes("clear"))
            return "\ue30d";
        return "\ue302";
    }

    IpcHandler {
        target: "control"
        function toggle(): void {
            ShellState.controlOpen = !ShellState.controlOpen;
        }
        function show(): void {
            ShellState.controlOpen = true;
        }
        function hide(): void {
            ShellState.controlOpen = false;
        }
    }

    // ---------- Media ----------
    readonly property var players: Mpris.players.values
    readonly property var player: players.find(p => p.isPlaying) ?? players[0] ?? null

    Timer {
        interval: 500
        repeat: true
        running: ShellState.controlOpen && (root.player?.isPlaying ?? false)
        onTriggered: root.player.positionChanged()
    }

    // ---------- Bluetooth (native) ----------
    property bool btExpanded: false
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btOn: btAdapter?.enabled ?? false
    readonly property var btDevices: Bluetooth.devices.values.filter(d => d.paired || d.connected)
    readonly property var btConnected: btDevices.filter(d => d.connected)

    // ---------- Wi-Fi (nmcli) ----------
    property bool wifiExpanded: false
    property bool wifiOn: false
    property string wifiSsid: ""
    property int wifiSignal: 0
    property var wifiNets: []
    property string connectTo: ""

    // "wifi" normally; "ethernet" when a wired connection is the one in use
    property string netMode: "wifi"
    property string ethDev: ""
    property string ethName: ""
    property string ethIp: ""
    readonly property bool onEthernet: netMode === "ethernet"
    readonly property string ethIcon: String.fromCodePoint(0xF0200)

    function parseNet(t) {
        const sec = {};
        let cur = "";
        for (const l of t.split("\n")) {
            if (l.startsWith("#")) {
                cur = l.slice(1).trim();
                sec[cur] = [];
            } else if (l.trim() !== "" && cur !== "") {
                sec[cur].push(l);
            }
        }

        wifiOn = ((sec.radio ?? [])[0] ?? "").trim() === "enabled";
        wifiSsid = "";
        wifiSignal = 0;
        for (const l of sec.wifi ?? []) {
            if (!l.startsWith("yes:"))
                continue;
            const p = l.replace(/\\:/g, "\u0001").split(":");
            wifiSsid = (p[1] || "").replace(/\u0001/g, ":");
            wifiSignal = parseInt(p[2]) || 0;
        }

        // wired link: a connected ethernet device
        let eth = null;
        for (const l of sec.dev ?? []) {
            const p = l.replace(/\\:/g, "\u0001").split(":");
            const state = p[1] || "";
            if (p[0] === "ethernet" && state.startsWith("connected") && !state.includes("local only"))
                eth = {
                    dev: p[2] || "",
                    name: (p[3] || "").replace(/\u0001/g, ":")
                };
        }
        const rm = ((sec.route ?? [])[0] ?? "").match(/\bdev (\S+)/);
        const routeDev = rm ? rm[1] : "";
        const ips = {};
        for (const l of sec.ip ?? []) {
            const m = l.match(/^\d+:\s+(\S+)\s+inet (\S+)/);
            if (m)
                ips[m[1]] = m[2];
        }

        // ethernet wins when Wi-Fi isn't connected, or when the wire owns the default route
        if (eth && (wifiSsid === "" || routeDev === "" || routeDev === eth.dev)) {
            netMode = "ethernet";
            ethDev = eth.dev;
            ethName = eth.name;
            ethIp = ips[eth.dev] ?? "";
        } else {
            netMode = "wifi";
            ethDev = "";
            ethName = "";
            ethIp = "";
        }
    }
    function parseWifiList(t) {
        const best = {};
        for (const l of t.split("\n")) {
            if (!l)
                continue;
            const p = l.replace(/\\:/g, "\u0001").split(":");
            const ssid = (p[1] || "").replace(/\u0001/g, ":");
            if (!ssid)
                continue;
            const sig = parseInt(p[2]) || 0;
            const o = {
                ssid: ssid,
                signal: sig,
                inUse: p[0] === "*"
            };
            const prev = best[ssid];
            if (!prev || o.inUse || (!prev.inUse && sig > prev.signal))
                best[ssid] = o;
        }
        wifiNets = Object.values(best).sort((a, b) => (b.inUse - a.inUse) || (b.signal - a.signal)).slice(0, 6);
    }

    Process {
        id: wifiStatus
        command: ["sh", "-c", 'echo "#radio"; nmcli radio wifi 2>/dev/null; echo "#dev"; nmcli -t -f TYPE,STATE,DEVICE,CONNECTION device status 2>/dev/null; echo "#route"; ip route show default 2>/dev/null | head -n1; echo "#ip"; ip -4 -o addr show scope global 2>/dev/null; echo "#wifi"; nmcli -t -f ACTIVE,SSID,SIGNAL dev wifi 2>/dev/null | grep "^yes" | head -n1']
        stdout: StdioCollector {
            onStreamFinished: root.parseNet(text)
        }
    }
    Process {
        id: wifiList
        command: ["sh", "-c", "nmcli -t -f IN-USE,SSID,SIGNAL dev wifi list 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.parseWifiList(text)
        }
    }
    Process {
        id: wifiToggle
        command: ["nmcli", "radio", "wifi", root.wifiOn ? "off" : "on"]
        onExited: wifiRefresh.restart()
    }
    Process {
        id: wifiConnect
        command: ["sh", "-c", 'nmcli dev wifi connect "$1" >/dev/null 2>&1 || notify-send "Wi-Fi" "Could not connect to $1 (a password may be needed)"', "sh", root.connectTo]
        onExited: {
            wifiRefresh.restart();
            root.kick(wifiList);
        }
    }
    Timer {
        id: wifiRefresh
        interval: 800
        onTriggered: {
            root.kick(wifiStatus);
            if (root.wifiExpanded)
                root.kick(wifiList);
        }
    }
    onWifiExpandedChanged: if (wifiExpanded)
        kick(wifiList)

    // ---------- Power profiles (powerprofilesctl) ----------
    property string profile: ""
    property var profilesAvail: []

    function hasProfile(n) {
        return profilesAvail.length === 0 || profilesAvail.includes(n);
    }
    function setProfile(n) {
        if (ppSet.running)
            return;
        ppSet.target = n;
        profile = n;
        ppSet.running = true;
    }

    Process {
        id: ppGet
        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: root.profile = text.trim()
        }
    }
    Process {
        id: ppList
        command: ["powerprofilesctl", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    const m = line.match(/^[\s*]*([a-z-]+):\s*$/);
                    if (m)
                        out.push(m[1]);
                }
                root.profilesAvail = out;
            }
        }
    }
    Process {
        id: ppSet
        property string target: ""
        command: ["powerprofilesctl", "set", target]
        onExited: root.kick(ppGet)
    }

    // ---------- Weather (wttr.in, no API key) ----------
    property var wx: null
    property double wxStamp: 0

    Process {
        id: wxProc
        command: ["sh", "-c", 'curl -sf -m 10 "https://wttr.in/$1?format=j1"', "sh", encodeURIComponent(root.weatherLocation)]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d0 = JSON.parse(text);
                    const d = d0.data ?? d0;
                    const c = d.current_condition[0];
                    const f = root.fahrenheit;
                    const u = f ? "°F" : "°C";
                    root.wx = {
                        temp: (f ? c.temp_F : c.temp_C) + u,
                        feels: (f ? c.FeelsLikeF : c.FeelsLikeC) + u,
                        desc: c.weatherDesc[0].value,
                        humidity: c.humidity + "%",
                        wind: f ? c.windspeedMiles + " MPH" : c.windspeedKmph + " KMH",
                        area: d.nearest_area?.[0]?.areaName?.[0]?.value ?? "",
                        days: d.weather.slice(0, 3).map(w => ({
                                    label: Qt.formatDateTime(new Date(w.date + "T12:00:00"), "ddd").toUpperCase(),
                                    icon: root.wxIcon(w.hourly?.[4]?.weatherDesc?.[0]?.value ?? ""),
                                    hi: (f ? w.maxtempF : w.maxtempC) + "°",
                                    lo: (f ? w.mintempF : w.mintempC) + "°"
                                }))
                    };
                    root.wxStamp = Date.now();
                } catch (e) {}
            }
        }
    }
    Timer {
        interval: 1200000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.kick(wxProc)
    }

    // ---------- Refresh while open ----------
    function refreshAll() {
        kick(wifiStatus);
        kick(ppGet);
        kick(ppList);
        if (wifiExpanded)
            kick(wifiList);
        if (Date.now() - wxStamp > 600000)
            kick(wxProc);
    }
    Connections {
        target: ShellState
        function onControlOpenChanged() {
            if (ShellState.controlOpen)
                root.refreshAll();
        }
    }
    Timer {
        interval: 8000
        repeat: true
        running: ShellState.controlOpen
        onTriggered: {
            root.kick(wifiStatus);
            root.kick(ppGet);
        }
    }

    // ---------- Shared components ----------
    component SectionLabel: RowLayout {
        id: sl
        property string label: ""
        Layout.fillWidth: true
        spacing: 8
        Text {
            text: "// " + sl.label
            color: Theme.dim
            font.family: root.fontFamily
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 1
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.faint
        }
    }

    component IconBtn: Rectangle {
        id: ib
        property string icon: ""
        property bool solid: false
        property bool usable: true
        signal clicked
        implicitWidth: 36
        implicitHeight: 36
        radius: 10
        color: solid ? Theme.accent : (ibArea.containsMouse && usable ? Theme.faint : "transparent")
        border.width: 2
        border.color: solid ? Theme.accent : Theme.line
        opacity: usable ? 1 : 0.35
        Text {
            anchors.centerIn: parent
            text: ib.icon
            color: ib.solid ? Theme.ink : Theme.paper
            font.family: root.fontFamily
            font.pixelSize: 15
        }
        MouseArea {
            id: ibArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: ib.usable
            onClicked: ib.clicked()
        }
    }

    component Tile: Rectangle {
        id: tile
        property string icon: ""
        property string label: ""
        property string sub: ""
        property bool active: false
        property bool expandable: false
        property bool expanded: false
        signal clicked
        signal expandClicked

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 56
        radius: 12
        color: active ? Theme.accent : Qt.alpha(Theme.paper, 0.05)
        border.width: 2
        border.color: active ? Theme.accent : (tileArea.containsMouse ? Theme.line : Qt.alpha(Theme.paper, 0.4))
        Behavior on color {
            ColorAnimation {
                duration: 120
            }
        }

        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: tile.clicked()
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: tile.expandable ? 0 : 12
            spacing: 12
            Text {
                text: tile.icon
                color: tile.active ? Theme.ink : Theme.paper
                font.family: root.fontFamily
                font.pixelSize: 20
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                spacing: 0
                Text {
                    text: tile.label
                    color: tile.active ? Theme.ink : Theme.paper
                    font.family: root.fontFamily
                    font.pixelSize: 12
                    font.bold: true
                    font.letterSpacing: 1
                }
                Text {
                    Layout.fillWidth: true
                    text: tile.sub
                    color: tile.active ? Qt.alpha(Theme.ink, 0.7) : Theme.dim
                    font.family: root.fontFamily
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }
            }
            Item {
                visible: tile.expandable
                Layout.preferredWidth: 34
                Layout.fillHeight: true
                Text {
                    anchors.centerIn: parent
                    text: tile.expanded ? "\uf077" : "\uf078"
                    color: tile.active ? Theme.ink : Theme.dim
                    font.family: root.fontFamily
                    font.pixelSize: 11
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: tile.expandClicked()
                }
            }
        }
    }

    component ProfileBtn: Rectangle {
        id: pb
        property string icon: ""
        property string label: ""
        property bool active: false
        property bool usable: true
        signal clicked
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 44
        radius: 10
        color: active ? Theme.accent : (pbArea.containsMouse && usable ? Theme.faint : "transparent")
        border.width: 2
        border.color: active ? Theme.accent : Theme.line
        opacity: usable ? 1 : 0.35
        ColumnLayout {
            anchors.centerIn: parent
            spacing: 1
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: pb.icon
                color: pb.active ? Theme.ink : Theme.paper
                font.family: root.fontFamily
                font.pixelSize: 15
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: pb.label
                color: pb.active ? Theme.ink : Theme.paper
                font.family: root.fontFamily
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 1
            }
        }
        MouseArea {
            id: pbArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: pb.usable
            onClicked: pb.clicked()
        }
    }

    // press once to arm, press again within 3s to run
    component ActionBtn: Rectangle {
        id: ab
        property string icon: ""
        property string label: ""
        property bool confirm: false
        property bool armed: false
        signal triggered
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 44
        radius: 10
        color: armed ? Theme.danger : (abArea.containsMouse ? Theme.faint : "transparent")
        border.width: 2
        border.color: armed ? Theme.danger : Theme.line
        Timer {
            id: disarm
            interval: 3000
            onTriggered: ab.armed = false
        }
        ColumnLayout {
            anchors.centerIn: parent
            spacing: 1
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: ab.icon
                color: ab.armed ? Theme.ink : Theme.paper
                font.family: root.fontFamily
                font.pixelSize: 15
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: ab.armed ? "SURE?" : ab.label
                color: ab.armed ? Theme.ink : Theme.paper
                font.family: root.fontFamily
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 1
            }
        }
        MouseArea {
            id: abArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: {
                if (ab.confirm && !ab.armed) {
                    ab.armed = true;
                    disarm.restart();
                } else {
                    ab.armed = false;
                    ab.triggered();
                }
            }
        }
    }

    // ---------- Window ----------
    PanelWindow {
        id: win
        visible: ShellState.controlOpen || panel.p > 0.001
        screen: Quickshell.screens[2] ?? Quickshell.screens[0]
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-control"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: ShellState.controlOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        // soft dim behind the panel, fades with the slide
        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Theme.ink, 0.35)
            opacity: panel.p
        }

        // click outside to close
        MouseArea {
            anchors.fill: parent
            onClicked: ShellState.controlOpen = false
        }
        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: ShellState.controlOpen = false
        }

        ZPanel {
            id: panel
            property real p: ShellState.controlOpen ? 1 : 0
            Behavior on p {
                NumberAnimation {
                    duration: ShellState.controlOpen ? 420 : 240
                    easing.type: ShellState.controlOpen ? Easing.OutQuint : Easing.InCubic
                }
            }
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: root.topOffset
            anchors.rightMargin: root.gap
            width: 440
            height: Math.min(inner.implicitHeight + 40, win.height - root.topOffset - 20)
            radius: 18
            ticks: false
            opacity: Math.min(1, p * 4)
            // slides in from the right edge of the screen, and back out again
            transform: Translate {
                x: (1 - panel.p) * (panel.width + root.gap + 40)
            }

            MouseArea {
                anchors.fill: parent
            }

            ScrollView {
                id: sv
                anchors.fill: parent
                anchors.margins: 20
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                ColumnLayout {
                    id: inner
                    width: sv.availableWidth
                    spacing: 10

                    // ----- Header -----
                    RowLayout {
                        Layout.fillWidth: true
                        opacity: root.stage(0)
                        transform: Translate {
                            y: (1 - root.stage(0)) * 12
                        }
                        ColumnLayout {
                            spacing: 0
                            Text {
                                text: "// SYSTEM STATUS"
                                color: Theme.dim
                                font.family: root.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                                font.letterSpacing: 1
                            }
                            Text {
                                text: "CONTROL"
                                color: Theme.paper
                                font.family: root.fontFamily
                                font.pixelSize: 28
                                font.bold: true
                                font.letterSpacing: 2
                            }
                        }
                        Item {
                            Layout.fillWidth: true
                        }
                        ColumnLayout {
                            spacing: 4
                            Layout.alignment: Qt.AlignTop
                            ZTag {
                                Layout.alignment: Qt.AlignRight
                                solid: true
                                tone: Theme.accent
                                text: Qt.formatDateTime(clk.date, "ddd MMM d").toUpperCase()
                            }
                            ZDots {
                                Layout.alignment: Qt.AlignRight
                                cols: 9
                                rows: 3
                                cell: 6
                                tone: Theme.accent
                            }
                        }
                    }

                    // ----- Media -----
                    SectionLabel {
                        label: "MEDIA"
                        opacity: root.stage(1)
                        transform: Translate {
                            y: (1 - root.stage(1)) * 12
                        }
                    }
                    Rectangle {
                        id: mediaCard
                        opacity: root.stage(1)
                        transform: Translate {
                            y: (1 - root.stage(1)) * 12
                        }
                        readonly property var pl: root.player
                        readonly property real frac: (pl && pl.lengthSupported && pl.length > 0) ? Math.min(1, pl.position / pl.length) : 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: 154
                        radius: 14
                        color: Qt.alpha(Theme.paper, 0.05)
                        border.width: 2
                        border.color: Qt.alpha(Theme.paper, 0.4)

                        ColumnLayout {
                            anchors.centerIn: parent
                            visible: mediaCard.pl === null
                            spacing: 6
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "NO SIGNAL"
                                color: Theme.accent
                                font.family: root.fontFamily
                                font.pixelSize: 20
                                font.bold: true
                                font.letterSpacing: 3
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "nothing is playing"
                                color: Theme.dim
                                font.family: root.fontFamily
                                font.pixelSize: 11
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 8
                            visible: mediaCard.pl !== null

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 14

                                Rectangle {
                                    Layout.preferredWidth: 98
                                    Layout.preferredHeight: 98
                                    Layout.alignment: Qt.AlignTop
                                    radius: 12
                                    color: Theme.faint
                                    border.width: 2
                                    border.color: Theme.line
                                    Image {
                                        id: art
                                        anchors.fill: parent
                                        anchors.margins: 4
                                        source: mediaCard.pl?.trackArtUrl ?? ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: art.status !== Image.Ready
                                        text: "\uf001"
                                        color: Theme.dim
                                        font.family: root.fontFamily
                                        font.pixelSize: 28
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 0
                                    Layout.fillHeight: true
                                    spacing: 3
                                    RowLayout {
                                        Layout.fillWidth: true
                                        ZTag {
                                            text: (mediaCard.pl?.identity ?? "").toUpperCase().slice(0, 14)
                                            tone: Theme.dim
                                            size: 10
                                        }
                                        Item {
                                            Layout.fillWidth: true
                                        }
                                        ZTag {
                                            text: (mediaCard.pl?.isPlaying ?? false) ? "PLAYING" : "PAUSED"
                                            solid: mediaCard.pl?.isPlaying ?? false
                                            tone: Theme.accent
                                            size: 10
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: mediaCard.pl?.trackTitle || "Unknown track"
                                        color: Theme.paper
                                        font.family: root.fontFamily
                                        font.pixelSize: 15
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: mediaCard.pl?.trackArtist || ""
                                        color: Theme.dim
                                        font.family: root.fontFamily
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                    Item {
                                        Layout.fillHeight: true
                                    }
                                    RowLayout {
                                        spacing: 8
                                        IconBtn {
                                            icon: "\uf048"
                                            usable: mediaCard.pl?.canGoPrevious ?? false
                                            onClicked: mediaCard.pl.previous()
                                        }
                                        IconBtn {
                                            solid: true
                                            icon: (mediaCard.pl?.isPlaying ?? false) ? "\uf04c" : "\uf04b"
                                            usable: mediaCard.pl?.canTogglePlaying ?? false
                                            onClicked: mediaCard.pl.togglePlaying()
                                        }
                                        IconBtn {
                                            icon: "\uf051"
                                            usable: mediaCard.pl?.canGoNext ?? false
                                            onClicked: mediaCard.pl.next()
                                        }
                                    }
                                }
                            }

                            // progress (click to seek)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text {
                                    text: root.fmt(mediaCard.pl?.position ?? 0)
                                    color: Theme.dim
                                    font.family: root.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 8
                                    radius: 4
                                    color: Theme.faint
                                    Rectangle {
                                        width: parent.width * mediaCard.frac
                                        height: parent.height
                                        radius: 4
                                        color: Theme.accent
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.topMargin: -6
                                        anchors.bottomMargin: -6
                                        onClicked: mouse => {
                                            const p = mediaCard.pl;
                                            if (p && p.canSeek && p.lengthSupported && p.length > 0)
                                                p.position = (mouse.x / width) * p.length;
                                        }
                                    }
                                }
                                Text {
                                    text: root.fmt(mediaCard.pl?.length ?? 0)
                                    color: Theme.dim
                                    font.family: root.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                        }
                    }

                    // ----- Quick toggles -----
                    SectionLabel {
                        label: "QUICK"
                        opacity: root.stage(2)
                        transform: Translate {
                            y: (1 - root.stage(2)) * 12
                        }
                    }
                    GridLayout {
                        Layout.fillWidth: true
                        opacity: root.stage(2)
                        transform: Translate {
                            y: (1 - root.stage(2)) * 12
                        }
                        columns: 2
                        columnSpacing: 8
                        rowSpacing: 8
                        uniformCellWidths: true

                        Tile {
                            icon: root.onEthernet ? root.ethIcon : "\uf1eb"
                            label: root.onEthernet ? "ETHERNET" : "WI-FI"
                            sub: root.onEthernet ? (root.ethIp !== "" ? root.ethIp : "CONNECTED") : (!root.wifiOn ? "OFF" : (root.wifiSsid !== "" ? root.wifiSsid : "NOT CONNECTED"))
                            active: root.onEthernet || root.wifiOn
                            expandable: true
                            expanded: root.wifiExpanded
                            onClicked: {
                                if (root.onEthernet) {
                                    root.wifiExpanded = !root.wifiExpanded;
                                    if (root.wifiExpanded)
                                        root.btExpanded = false;
                                } else {
                                    root.kick(wifiToggle);
                                }
                            }
                            onExpandClicked: {
                                root.wifiExpanded = !root.wifiExpanded;
                                if (root.wifiExpanded)
                                    root.btExpanded = false;
                            }
                        }
                        Tile {
                            icon: "\uf294"
                            label: "BLUETOOTH"
                            sub: root.btAdapter === null ? "NO ADAPTER" : !root.btOn ? "OFF" : root.btConnected.length === 0 ? "NO DEVICE" : root.btConnected.length === 1 ? root.btConnected[0].name : root.btConnected.length + " DEVICES"
                            active: root.btOn
                            expandable: true
                            expanded: root.btExpanded
                            onClicked: {
                                if (root.btAdapter)
                                    root.btAdapter.enabled = !root.btAdapter.enabled;
                            }
                            onExpandClicked: {
                                root.btExpanded = !root.btExpanded;
                                if (root.btExpanded)
                                    root.wifiExpanded = false;
                            }
                        }
                        Tile {
                            icon: "\uf186"
                            label: "DO NOT DISTURB"
                            sub: ShellState.dnd ? "ON" : "OFF"
                            active: ShellState.dnd
                            onClicked: ShellState.dnd = !ShellState.dnd
                        }
                        Tile {
                            icon: "\uf0f3"
                            label: "NOTIFICATIONS"
                            sub: "OPEN CENTER"
                            onClicked: {
                                ShellState.controlOpen = false;
                                ShellState.centerOpen = true;
                            }
                        }
                    }

                    // ----- Expanded Wi-Fi / Bluetooth list -----
                    Rectangle {
                        visible: root.wifiExpanded || root.btExpanded
                        Layout.fillWidth: true
                        implicitHeight: detailCol.implicitHeight + 20
                        radius: 12
                        color: Qt.alpha(Theme.paper, 0.04)
                        border.width: 1
                        border.color: Theme.faint

                        ColumnLayout {
                            id: detailCol
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 4
                            Text {
                                text: root.wifiExpanded ? (root.onEthernet ? "ETHERNET" : "WI-FI NETWORKS") : "BLUETOOTH DEVICES"
                                color: Theme.accent
                                font.family: root.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                                font.letterSpacing: 1
                            }
                            Text {
                                visible: !(root.wifiExpanded && root.onEthernet) && (root.wifiExpanded ? root.wifiNets.length : root.btDevices.length) === 0
                                text: "NOTHING FOUND"
                                color: Theme.dim
                                font.family: root.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                            }
                            // wired details, shown instead of the Wi-Fi list while on ethernet
                            ColumnLayout {
                                visible: root.wifiExpanded && root.onEthernet
                                Layout.fillWidth: true
                                spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 32
                                    Layout.leftMargin: 8
                                    Layout.rightMargin: 8
                                    spacing: 8
                                    Rectangle {
                                        Layout.preferredWidth: 8
                                        Layout.preferredHeight: 8
                                        radius: 3
                                        color: Theme.accent
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: root.ethName !== "" ? root.ethName : root.ethDev
                                        color: Theme.paper
                                        font.family: root.fontFamily
                                        font.pixelSize: 12
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                    ZTag {
                                        text: root.ethDev.toUpperCase()
                                        tone: Theme.dim
                                        size: 9
                                    }
                                    ZTag {
                                        text: "CONNECTED"
                                        tone: Theme.accent
                                        size: 9
                                    }
                                }
                                Text {
                                    visible: root.ethIp !== ""
                                    Layout.leftMargin: 8
                                    text: "IP  " + root.ethIp
                                    color: Theme.dim
                                    font.family: root.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 32
                                    radius: 8
                                    color: wsArea.containsMouse ? Theme.faint : "transparent"
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        spacing: 8
                                        Text {
                                            Layout.fillWidth: true
                                            text: "WI-FI RADIO"
                                            color: Theme.paper
                                            font.family: root.fontFamily
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                        ZTag {
                                            text: root.wifiOn ? "ON" : "OFF"
                                            solid: root.wifiOn
                                            tone: root.wifiOn ? Theme.accent : Theme.dim
                                            size: 9
                                        }
                                    }
                                    MouseArea {
                                        id: wsArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: root.kick(wifiToggle)
                                    }
                                }
                            }
                            Repeater {
                                model: root.wifiExpanded ? (root.onEthernet ? [] : root.wifiNets) : root.btDevices
                                Rectangle {
                                    id: dRow
                                    required property var modelData
                                    readonly property bool isWifi: root.wifiExpanded
                                    readonly property bool on: isWifi ? modelData.inUse : modelData.connected
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 32
                                    radius: 8
                                    color: dArea.containsMouse ? Theme.faint : "transparent"
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        spacing: 8
                                        Rectangle {
                                            Layout.preferredWidth: 8
                                            Layout.preferredHeight: 8
                                            radius: 3
                                            color: dRow.on ? Theme.accent : "transparent"
                                            border.width: 1
                                            border.color: dRow.on ? Theme.accent : Theme.dim
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: dRow.isWifi ? dRow.modelData.ssid : dRow.modelData.name
                                            color: Theme.paper
                                            font.family: root.fontFamily
                                            font.pixelSize: 12
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }
                                        ZTag {
                                            text: dRow.isWifi ? dRow.modelData.signal + "%" : (dRow.on ? "CONNECTED" : (dRow.modelData.batteryAvailable ? Math.round(dRow.modelData.battery * 100) + "%" : "PAIRED"))
                                            tone: dRow.on ? Theme.accent : Theme.dim
                                            size: 9
                                        }
                                    }
                                    MouseArea {
                                        id: dArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: {
                                            if (dRow.isWifi) {
                                                if (!dRow.modelData.inUse) {
                                                    root.connectTo = dRow.modelData.ssid;
                                                    root.kick(wifiConnect);
                                                }
                                            } else if (dRow.modelData.connected) {
                                                dRow.modelData.disconnect();
                                            } else {
                                                dRow.modelData.connect();
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ----- Power profile -----
                    SectionLabel {
                        label: "POWER MODE"
                        opacity: root.stage(3)
                        transform: Translate {
                            y: (1 - root.stage(3)) * 12
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        opacity: root.stage(3)
                        transform: Translate {
                            y: (1 - root.stage(3)) * 12
                        }
                        ProfileBtn {
                            icon: "\uf06c"
                            label: "SAVER"
                            active: root.profile === "power-saver"
                            usable: root.hasProfile("power-saver")
                            onClicked: root.setProfile("power-saver")
                        }
                        ProfileBtn {
                            icon: "\uf24e"
                            label: "BALANCED"
                            active: root.profile === "balanced"
                            usable: root.hasProfile("balanced")
                            onClicked: root.setProfile("balanced")
                        }
                        ProfileBtn {
                            icon: "\uf0e7"
                            label: "PERFORMANCE"
                            active: root.profile === "performance"
                            usable: root.hasProfile("performance")
                            onClicked: root.setProfile("performance")
                        }
                    }

                    // ----- Weather -----
                    SectionLabel {
                        label: root.wx && root.wx.area !== "" ? "WEATHER / " + root.wx.area.toUpperCase() : "WEATHER"
                        opacity: root.stage(4)
                        transform: Translate {
                            y: (1 - root.stage(4)) * 12
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 112
                        opacity: root.stage(4)
                        transform: Translate {
                            y: (1 - root.stage(4)) * 12
                        }
                        radius: 14
                        color: Qt.alpha(Theme.paper, 0.05)
                        border.width: 2
                        border.color: Qt.alpha(Theme.paper, 0.4)

                        ColumnLayout {
                            anchors.centerIn: parent
                            visible: root.wx === null
                            spacing: 4
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "NO DATA"
                                color: Theme.accent
                                font.family: root.fontFamily
                                font.pixelSize: 18
                                font.bold: true
                                font.letterSpacing: 3
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "weather needs an internet connection"
                                color: Theme.dim
                                font.family: root.fontFamily
                                font.pixelSize: 10
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 12
                            visible: root.wx !== null

                            Text {
                                text: root.wxIcon(root.wx?.desc ?? "")
                                color: Theme.accent
                                font.family: root.fontFamily
                                font.pixelSize: 40
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                spacing: 1
                                Text {
                                    text: root.wx?.temp ?? ""
                                    color: Theme.paper
                                    font.family: root.fontFamily
                                    font.pixelSize: 28
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: (root.wx?.desc ?? "").toUpperCase()
                                    color: Theme.accent
                                    font.family: root.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                    font.letterSpacing: 1
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "FEELS " + (root.wx?.feels ?? "") + "  ·  " + (root.wx?.humidity ?? "") + "  ·  " + (root.wx?.wind ?? "")
                                    color: Theme.dim
                                    font.family: root.fontFamily
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                }
                            }
                            Rectangle {
                                Layout.preferredWidth: 1
                                Layout.fillHeight: true
                                color: Theme.faint
                            }
                            Repeater {
                                model: root.wx?.days ?? []
                                ColumnLayout {
                                    required property var modelData
                                    Layout.preferredWidth: 46
                                    spacing: 2
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: parent.modelData.label
                                        color: Theme.dim
                                        font.family: root.fontFamily
                                        font.pixelSize: 9
                                        font.bold: true
                                        font.letterSpacing: 1
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: parent.modelData.icon
                                        color: Theme.paper
                                        font.family: root.fontFamily
                                        font.pixelSize: 18
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: parent.modelData.hi + " / " + parent.modelData.lo
                                        color: Theme.paper
                                        font.family: root.fontFamily
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }
                            }
                        }
                    }

                    // ----- Session -----
                    SectionLabel {
                        label: "SESSION"
                        opacity: root.stage(5)
                        transform: Translate {
                            y: (1 - root.stage(5)) * 12
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        opacity: root.stage(5)
                        transform: Translate {
                            y: (1 - root.stage(5)) * 12
                        }
                        ActionBtn {
                            icon: "\uf023"
                            label: "LOCK"
                            onTriggered: ShellState.locked = true
                        }
                        ActionBtn {
                            icon: "\uf186"
                            label: "SLEEP"
                            confirm: true
                            onTriggered: {
                                ShellState.locked = true;
                                Quickshell.execDetached(["systemctl", "suspend"]);
                            }
                        }
                        ActionBtn {
                            icon: "\uf08b"
                            label: "LOG OUT"
                            confirm: true
                            onTriggered: Quickshell.execDetached(["sh", "-c", "command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"])
                        }
                        ActionBtn {
                            icon: "\uf021"
                            label: "REBOOT"
                            confirm: true
                            onTriggered: Quickshell.execDetached(["systemctl", "reboot"])
                        }
                        ActionBtn {
                            icon: "\uf011"
                            label: "POWER"
                            confirm: true
                            onTriggered: Quickshell.execDetached(["systemctl", "poweroff"])
                        }
                    }

                    // footer decoration
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        opacity: root.stage(5)
                        transform: Translate {
                            y: (1 - root.stage(5)) * 12
                        }
                        ZCode {
                            tone: Theme.dim
                            implicitWidth: 70
                            implicitHeight: 14
                        }
                        Item {
                            Layout.fillWidth: true
                        }
                        ZStripes {
                            implicitWidth: 70
                            implicitHeight: 10
                            stripe: Theme.accent
                        }
                    }
                }
            }
        }
    }
}
