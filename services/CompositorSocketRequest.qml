import QtQuick
import Quickshell.Io

// one message on a connection of its own, as the event stream owns its socket; gone with the answer
Socket {
    id: root

    required property string message
    signal answered()

    Component.onCompleted: connected = true
    onConnectedChanged: {
        if (connected) {
            write(root.message + "\n")
            flush()
        }
    }
    onError: root.destroy()
    parser: SplitParser {
        onRead: {
            root.answered()
            root.destroy()
        }
    }
    property Timer _deadline: Timer {
        interval: 3000
        running: true
        onTriggered: root.destroy()
    }
}
