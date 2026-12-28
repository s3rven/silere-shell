import QtQuick

// a title can change with every frame of a spinner, and a list that followed would wake every reader of the window
// model. Titles are read off these counters instead: the window in front at most once per interval, the ones nothing
// paints in batches
QtObject {
    id: root

    property int front: 0
    property int all: 0

    function sync(): void {
        root.front++
        root.all++
    }
    function arm(focused: bool): void {
        if (!ShellSettings.showWindowTitle || Idle.isIdle) return
        const timer = focused ? root.frontTimer : root.allTimer
        if (!timer.running) timer.start()
    }
    function stop(): void {
        root.frontTimer.stop()
        root.allTimer.stop()
    }

    readonly property Timer frontTimer: Timer {
        interval: 180
        onTriggered: root.front++
    }
    readonly property Timer allTimer: Timer {
        interval: 1500
        onTriggered: root.all++
    }

    property Connections _idleConn: Connections {
        target: Idle
        function onIsIdleChanged() {
            if (Idle.isIdle) root.stop()
            else root.sync()
        }
    }
    property Connections _settingsConn: Connections {
        target: ShellSettings
        function onShowWindowTitleChanged(): void {
            root.stop()
            root.sync()
        }
    }
}
