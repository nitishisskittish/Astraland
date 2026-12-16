pragma Singleton
import Quickshell
import QtQuick

Singleton {
    property bool dnd: false
    property bool centerOpen: false
    property bool controlOpen: false
    property bool locked: false

    onControlOpenChanged: if (controlOpen) centerOpen = false
    onCenterOpenChanged: if (centerOpen) controlOpen = false
}
