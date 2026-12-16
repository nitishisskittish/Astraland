pragma Singleton
import Quickshell
import QtQuick
import "."

Singleton {
    readonly property var c: Colors.colors

    readonly property color ink: c.bg_dark ?? c.bg ?? "#0d0d10"
    readonly property color paper: c.fg ?? "#eeeae0"

    readonly property color accent: c.accent ?? c.accent1 ?? c.highlight1 ?? "#d7ff3f"
    readonly property color accent2: c.accent2 ?? c.highlight2 ?? "#ff9f43"

    readonly property color danger: c.red ?? "#ff4d4d"
    readonly property color dim: c.muted ?? "#8a8a93"
    readonly property color stat: c.stat_color ?? "#eeeae0"

    readonly property color line: Qt.alpha(paper, 0.85)
    readonly property color faint: Qt.alpha(paper, 0.12)

    readonly property string font: "JetBrainsMono Nerd Font"
}
