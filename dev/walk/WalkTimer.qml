import QtQuick

// what every Timer in the walked copy becomes: one that knows where it is written and tells when it fires
Timer {
    id: root
    property string walkAt: ""
    onTriggered: Walked.fired(root)
    Component.onCompleted: Walked.timers.add(root)
    Component.onDestruction: Walked.timers.delete(root)
}
