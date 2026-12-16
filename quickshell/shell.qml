import QtQuick
import QtQuick.Controls

ApplicationWindow {
    Loader {
        source: "notifications.qml"
    }
    Loader {
        source: "bar.qml"
    }
    Loader {
        source: "launcher.qml"
    }
    Loader {
        source: "control.qml"
    }
    Loader {
        source: "lock.qml"
    }
}
