import Quickshell.Io

// and every Process
Process {
    id: root
    property string walkAt: ""
    onStarted: Walked.started(root)
}
