import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pam
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "."

Scope {
    id: root
    property string fontFamily: Theme.font

    // PAM service used to check your password. "login" works on most setups; if every
    // correct password is rejected, try "system-auth".
    property string pamConfig: "login"

    // Auto-lock after this many idle seconds. 0 = disabled (e.g. set 300 for 5 minutes).
    property int idleTimeout: 0

    // Wallpaper look. The wallpaper is read from `awww query`; if that fails, set a fallback path.
    property string wallpaperFallback: ""
    property bool blurWallpaper: true
    property real wallpaperDim: 0.5      // 0 = full wallpaper, 1 = solid dark
    property real panelOpacity: 0.78     // how solid the center card is (lower = more wallpaper shows through)

    property string buffer: ""
    property bool busy: false
    property bool failed: false
    property bool unlocking: false
    property var wallpapers: ({})
    readonly property string user: Quickshell.env("USER")

    SystemClock {
        id: clk
        precision: SystemClock.Minutes
    }

    IpcHandler {
        target: "lock"
        function lock(): void {
            ShellState.locked = true;
        }
    }

    IdleMonitor {
        enabled: root.idleTimeout > 0 && !ShellState.locked
        timeout: root.idleTimeout
        onIsIdleChanged: if (isIdle)
            ShellState.locked = true
    }

    Connections {
        target: ShellState
        function onLockedChanged() {
            if (ShellState.locked) {
                ShellState.controlOpen = false;
                ShellState.centerOpen = false;
                root.buffer = "";
                root.failed = false;
                root.busy = false;
                root.unlocking = false;
            }
        }
    }

    // ---------- Wallpaper lookup ----------
    Process {
        id: wpQuery
        command: ["sh", "-c", "awww query 2>/dev/null || swww query 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {};
                for (const l of text.split("\n")) {
                    const r = l.match(/(\S+): \d+x\d+, scale: [\d.]+, currently displaying: image: (.+)$/);
                    if (r)
                        m[r[1]] = r[2].trim();
                }
                root.wallpapers = m;
            }
        }
    }
    Timer {
        interval: 30000
        repeat: true
        running: !ShellState.locked
        triggeredOnStart: true
        onTriggered: if (!wpQuery.running)
            wpQuery.running = true
    }

    // ---------- Authentication ----------
    PamContext {
        id: pam
        config: root.pamConfig
        onPamMessage: {
            if (pam.responseRequired)
                pam.respond(root.buffer);
        }
        onCompleted: result => {
            root.busy = false;
            root.buffer = "";
            if (result === PamResult.Success) {
                root.failed = false;
                root.unlocking = true;   // scenes play the exit animation, then call finishUnlock()
                unlockFallback.restart();
            } else {
                root.failed = true;
                failTimer.restart();
            }
        }
        onError: {
            root.busy = false;
            root.buffer = "";
            root.failed = true;
            failTimer.restart();
        }
    }
    // if PAM never answers (e.g. the machine slept mid-check), don't stay stuck on "VERIFYING"
    Timer {
        id: busyGuard
        interval: 8000
        running: root.busy
        onTriggered: {
            pam.abort();
            root.busy = false;
            root.buffer = "";
        }
    }
    Timer {
        id: failTimer
        interval: 2500
        onTriggered: root.failed = false
    }

    function finishUnlock() {
        unlockFallback.stop();
        if (ShellState.locked)
            ShellState.locked = false;
        unlocking = false;
    }
    // safety net: a correct password always unlocks, even if an animation never reports back
    Timer {
        id: unlockFallback
        interval: 800
        onTriggered: root.finishUnlock()
    }

    function submit() {
        if (busy || unlocking || buffer.length === 0)
            return;
        busy = true;
        failed = false;
        pam.start();
    }
    function handleKey(e) {
        e.accepted = true;
        if (busy || unlocking)
            return;
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)
            submit();
        else if (e.key === Qt.Key_Backspace)
            buffer = buffer.slice(0, -1);
        else if (e.key === Qt.Key_Escape)
            buffer = "";
        else if ((e.modifiers & Qt.ControlModifier) && e.key === Qt.Key_U)
            buffer = "";
        else if (e.text.length > 0 && e.text.charCodeAt(0) >= 32 && e.text.charCodeAt(0) !== 127) {
            buffer += e.text;
            failed = false;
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

    WlSessionLock {
        id: lock
        locked: ShellState.locked

        WlSessionLockSurface {
            id: surface
            color: Theme.ink

            Item {
                id: scene
                anchors.fill: parent
                focus: true

                // 0 = hidden, 1 = fully shown. Drives every animation below.
                property real t: 0
                function sub(a, b) {
                    const x = Math.max(0, Math.min(1, (t - a) / (b - a)));
                    return x * x * (3 - 2 * x);
                }

                readonly property string wp: {
                    const name = surface.screen?.name ?? "";
                    return root.wallpapers[name] ?? Object.values(root.wallpapers)[0] ?? root.wallpaperFallback;
                }

                Keys.onPressed: event => root.handleKey(event)
                Component.onCompleted: {
                    forceActiveFocus();
                    enterAnim.start();
                }

                NumberAnimation {
                    id: enterAnim
                    target: scene
                    property: "t"
                    from: 0
                    to: 1
                    duration: 700
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    id: exitAnim
                    target: scene
                    property: "t"
                    to: 0
                    duration: 420
                    easing.type: Easing.InCubic
                    onFinished: root.finishUnlock()
                }
                Connections {
                    target: root
                    function onUnlockingChanged() {
                        if (root.unlocking) {
                            enterAnim.stop();
                            exitAnim.start();
                        }
                    }
                }

                // after sleep/resume the surface can come back without input focus:
                // keep re-claiming it, and let a click do it too
                Timer {
                    interval: 400
                    repeat: true
                    running: true
                    onTriggered: if (!scene.activeFocus)
                        scene.forceActiveFocus()
                }
                MouseArea {
                    anchors.fill: parent
                    onPressed: mouse => {
                        scene.forceActiveFocus();
                        mouse.accepted = false;
                    }
                }

                // ----- background: solid, then the wallpaper, then blur + dim fade in over it -----
                Rectangle {
                    anchors.fill: parent
                    color: Theme.ink
                }
                Image {
                    id: wpImage
                    anchors.fill: parent
                    source: scene.wp !== "" ? "file://" + encodeURI(scene.wp) : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    sourceSize.width: scene.width
                    sourceSize.height: scene.height
                }
                MultiEffect {
                    anchors.fill: wpImage
                    source: wpImage
                    visible: root.blurWallpaper && wpImage.status === Image.Ready
                    blurEnabled: true
                    blur: 1.0
                    blurMax: 48
                    autoPaddingEnabled: false
                    opacity: scene.sub(0, 0.7)
                }
                Rectangle {
                    anchors.fill: parent
                    color: Theme.ink
                    opacity: root.wallpaperDim * scene.sub(0, 0.7)
                }

                // ----- hazard strips slide in from the edges -----
                ZStripes {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: -height * (1 - scene.sub(0.05, 0.5))
                    height: 16
                    stripe: Theme.accent
                }
                ZStripes {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottomMargin: -height * (1 - scene.sub(0.05, 0.5))
                    height: 16
                    stripe: Theme.accent
                }

                // ----- decoration fades in late -----
                ZDots {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 56
                    anchors.bottomMargin: 56
                    cols: 24
                    rows: 8
                    cell: 16
                    tone: Qt.alpha(Theme.accent, 0.22)
                    opacity: scene.sub(0.5, 1)
                }
                Text {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.leftMargin: 56
                    anchors.topMargin: 48
                    text: "// SESSION LOCKED"
                    color: Theme.paper
                    opacity: 0.75 * scene.sub(0.5, 1)
                    font.family: root.fontFamily
                    font.pixelSize: 12
                    font.bold: true
                    font.letterSpacing: 2
                }
                ZCode {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: 56
                    anchors.bottomMargin: 48
                    tone: Theme.paper
                    opacity: 0.6 * scene.sub(0.5, 1)
                    implicitWidth: 120
                    implicitHeight: 22
                }

                // ----- center card: CRT turn-on (line grows wide, then opens vertically) -----
                ZPanel {
                    id: card
                    anchors.centerIn: parent
                    width: Math.min(620, parent.width - 80)
                    height: 380
                    radius: 22
                    fill: Qt.alpha(Theme.ink, root.panelOpacity)
                    opacity: scene.sub(0.08, 0.22)
                    transform: Scale {
                        origin.x: card.width / 2
                        origin.y: card.height / 2
                        xScale: 0.04 + 0.96 * scene.sub(0.1, 0.45)
                        yScale: 0.012 + 0.988 * scene.sub(0.42, 0.85)
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 34
                        spacing: 10
                        opacity: scene.sub(0.6, 0.95)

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
                            Item {
                                Layout.fillWidth: true
                            }
                            ZTag {
                                text: "LOCKED"
                                solid: true
                                tone: Theme.accent
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            Text {
                                text: Qt.formatDateTime(clk.date, "hh:mm")
                                color: Theme.paper
                                font.family: root.fontFamily
                                font.pixelSize: 92
                                font.bold: true
                                font.letterSpacing: 2
                            }
                            ZTag {
                                Layout.alignment: Qt.AlignBottom
                                Layout.bottomMargin: 18
                                text: Qt.formatDateTime(clk.date, "AP")
                                tone: Theme.accent
                            }
                            Item {
                                Layout.fillWidth: true
                            }
                            ZDots {
                                Layout.alignment: Qt.AlignTop
                                cols: 8
                                rows: 4
                                cell: 8
                                tone: Theme.accent
                            }
                        }
                        Text {
                            text: Qt.formatDateTime(clk.date, "dddd, MMMM d").toUpperCase()
                            color: Theme.dim
                            font.family: root.fontFamily
                            font.pixelSize: 14
                            font.bold: true
                            font.letterSpacing: 2
                        }

                        Item {
                            Layout.fillHeight: true
                        }

                        // access code field
                        Rectangle {
                            id: field
                            Layout.fillWidth: true
                            Layout.preferredHeight: 54
                            radius: 12
                            color: Qt.alpha(Theme.paper, 0.06)
                            border.width: 2
                            border.color: root.failed ? Theme.danger : (root.busy || root.unlocking ? Theme.accent2 : Theme.accent)
                            transform: Translate {
                                id: shk
                                x: 0
                            }

                            SequentialAnimation {
                                id: shakeAnim
                                NumberAnimation {
                                    target: shk
                                    property: "x"
                                    to: -12
                                    duration: 50
                                }
                                NumberAnimation {
                                    target: shk
                                    property: "x"
                                    to: 12
                                    duration: 80
                                }
                                NumberAnimation {
                                    target: shk
                                    property: "x"
                                    to: -8
                                    duration: 70
                                }
                                NumberAnimation {
                                    target: shk
                                    property: "x"
                                    to: 8
                                    duration: 70
                                }
                                NumberAnimation {
                                    target: shk
                                    property: "x"
                                    to: 0
                                    duration: 50
                                }
                            }
                            Connections {
                                target: root
                                function onFailedChanged() {
                                    if (root.failed)
                                        shakeAnim.restart();
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 12
                                spacing: 12
                                Text {
                                    text: ">_"
                                    color: root.failed ? Theme.danger : Theme.accent
                                    font.family: root.fontFamily
                                    font.pixelSize: 16
                                    font.bold: true
                                }
                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: root.buffer.length === 0 && !root.busy && !root.unlocking
                                        text: "ENTER ACCESS CODE"
                                        color: Theme.dim
                                        font.family: root.fontFamily
                                        font.pixelSize: 13
                                        font.bold: true
                                        font.letterSpacing: 1
                                    }
                                    Row {
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 6
                                        Repeater {
                                            model: Math.min(root.buffer.length, 28)
                                            Rectangle {
                                                width: 10
                                                height: 10
                                                radius: 3
                                                color: Theme.paper
                                            }
                                        }
                                        Rectangle {
                                            visible: !root.busy && !root.unlocking
                                            width: 2
                                            height: 18
                                            color: Theme.accent
                                            SequentialAnimation on opacity {
                                                loops: Animation.Infinite
                                                NumberAnimation {
                                                    to: 0.1
                                                    duration: 550
                                                }
                                                NumberAnimation {
                                                    to: 1
                                                    duration: 550
                                                }
                                            }
                                        }
                                    }
                                }
                                ZTag {
                                    text: root.unlocking ? "GRANTED" : (root.busy ? "VERIFYING" : (root.failed ? "DENIED" : root.user.toUpperCase()))
                                    solid: root.failed || root.unlocking
                                    tone: root.failed ? Theme.danger : (root.unlocking ? Theme.accent : Theme.dim)
                                    size: 10
                                }
                            }
                        }

                        Text {
                            Layout.preferredHeight: 14
                            text: root.failed ? "ACCESS DENIED - TRY AGAIN" : ""
                            color: Theme.danger
                            font.family: root.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                            font.letterSpacing: 1
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14
                            KeyCap {
                                label: "ENTER"
                            }
                            Text {
                                text: "UNLOCK"
                                color: Theme.dim
                                font.family: root.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                font.letterSpacing: 1
                            }
                            KeyCap {
                                label: "ESC"
                            }
                            Text {
                                text: "CLEAR"
                                color: Theme.dim
                                font.family: root.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                font.letterSpacing: 1
                            }
                            Item {
                                Layout.fillWidth: true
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
    }
}
