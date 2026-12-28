import QtQuick
import Quickshell.Io

// a compositor's event stream: `greeting` asks for it, then one line per event. Socket.connected is both the current
// state and the connect request. A compositor restart drops it to false, so it retries until the replacement answers
Socket {
    id: root

    required property string greeting
    signal line(string text)
    signal dropped()

    property int _failures: 0
    property Timer _retry: Timer {
        id: _reconnect
        interval: Math.min(30000, 1500 * Math.pow(2, root._failures))
        repeat: true
        running: root.path.length > 0 && !root.connected
        onTriggered: {
            root._failures = Math.min(5, root._failures + 1)
            root.connected = true
        }
    }

    connected: false
    parser: SplitParser {
        splitMarker: "\n"
        onRead: line => root.line(line)
    }
    Component.onCompleted: connected = true
    onConnectedChanged: {
        if (connected) {
            root._failures = 0
            write(root.greeting + "\n")
            flush()
        } else {
            root.dropped()
            _reconnect.restart()
        }
    }
}
