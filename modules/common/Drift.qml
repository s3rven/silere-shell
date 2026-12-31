import QtQuick
import "../../config"

// a slow motion on the shell's one clock for them: `stepped` at about 30 a second while it runs. A per-frame animation
// redraws the whole menu at the display's rate, for steps nobody can tell apart
Item {
    id: root

    property bool running: false
    signal stepped(int ms)

    visible: false
    Connections {
        target: Motion
        enabled: root.running
        function onDrifted(ms: int): void { root.stepped(ms) }
    }

    property bool _counted: false
    function _count(): void {
        if (root.running === root._counted) return
        root._counted = root.running
        Motion.drifting += root.running ? 1 : -1
    }
    onRunningChanged: root._count()
    Component.onCompleted: root._count()
    Component.onDestruction: if (root._counted) Motion.drifting--
}
