pragma ComponentBehavior: Bound

import QtQuick
import "../../config"
import "../../services"
import "../common"
import "controls"

Item {
    id: root

    required property bool active
    property alias lockRow: _powLock
    function usableRows(): var { return _actions.children.filter(row => row._canActivate === true) }

    implicitHeight: _actions.implicitHeight
    enabled: active
    focus: active

    // packages being replaced: said, not refused
    readonly property string _upgrading: Updates.upgrading ? "Updating…" : ""

    // the rail is built on each open with active already set, which runs no change handler
    Component.onCompleted: if (active) root._opened()
    onActiveChanged: {
        if (active) root._opened()
        else _arm.clear()
    }
    ArmConfirm { id: _arm }

    // the Lock row takes its locker from the tool scan: one installed after a "Nothing answered" alert is found on the next open
    function _opened(): void {
        Session.refresh()
        SystemTools.refreshIfStale(10000)
    }

    function _runAction(command, title: string, session = true): void {
        MenuState.close()
        SystemAlerts.runOrNotify(command, title, session)
    }

    Column {
        id: _actions
        width: parent.width

        // as the app list's title beside notifications
        ShellText {
            x: 8
            height: Metrics.rowHeightFor(32)
            verticalAlignment: Text.AlignVCenter
            text: "Power"
            color: Theme.withAlpha(Theme.text, 0.88)
            font.pixelSize: Settings.fontSize
            font.weight: Font.DemiBold
        }

        PowerRailRow {
            id: _powLock
            width: parent.width
            label: "Lock"
            glyph: "󰍁"
            value: Session.busy && !Session.sleepPending ? "Locking…" : ""
            enabled: SystemTools.commandAvailable(Settings.lockCommand)
            // the loginctl fallback reports success with nothing listening: confirm it, or say the screen stayed unlocked
            onTriggered: {
                if (Settings.lockCommand[0] === "loginctl" && Session.lockConfirmed()) MenuState.close()
                else root._runAction(Settings.lockCommand, "Lock failed", false)
            }
        }

        PowerRailRow {
            width: parent.width
            // only where the lock can be confirmed before sleep; elsewhere it could only ever sit dimmed
            visible: !Compositor.caps.unconfirmedLock
            label: "Lock & sleep"
            glyph: "󰌾"
            value: Session.sleepPending && Session.next === "sleep" ? "Locking…" : ""
            enabled: Session.canLockSleep && !Session.busy
            onTriggered: { if (Session.lockAndSleep()) MenuState.close() }
        }

        PowerRailRow {
            width: parent.width
            label: "Sleep"
            glyph: "󰒲"
            enabled: SystemTools.commandAvailable(Settings.suspendCommand)
            onTriggered: { Audio.pauseForSleep(); root._runAction(Session.sleepCommand, "Sleep failed") }
        }

        PowerRailRow {
            width: parent.width
            visible: Session.canHibernate
            label: "Hibernate"
            glyph: "󰜗"
            // locks first where that can be confirmed. One row, not a pair as for sleep: the longer name did not fit the rail
            value: Session.sleepPending && Session.next === "hibernate" ? "Locking…" : ""
            enabled: !Session.busy && SystemTools.commandAvailable(Settings.hibernateCommand)
            onTriggered: {
                if (!Session.canLockSleep) {
                    Audio.pauseForSleep()
                    root._runAction(Settings.hibernateCommand, "Hibernate failed")
                } else if (Session.lockAndHibernate()) MenuState.close()
            }
        }

        PowerRailRow {
            width: parent.width
            label: "Log out"
            glyph: "󰍃"
            value: root._upgrading
            enabled: SystemTools.commandAvailable(Settings.logoutCommand)
            confirm: _arm
            dangerous: true
            onTriggered: root._runAction(Settings.logoutCommand, "Log out failed")
        }

        PowerRailRow {
            width: parent.width
            label: "Reboot"
            glyph: "󰑐"
            value: root._upgrading || (Updates.restartNeeded ? "Needed" : "")
            enabled: SystemTools.commandAvailable(Settings.rebootCommand)
            confirm: _arm
            dangerous: true
            onTriggered: root._runAction(Settings.rebootCommand, "Reboot failed")
        }

        PowerRailRow {
            width: parent.width
            label: "Power off"
            glyph: "󰐥"
            value: root._upgrading
            enabled: SystemTools.commandAvailable(Settings.poweroffCommand)
            confirm: _arm
            dangerous: true
            onTriggered: root._runAction(Settings.poweroffCommand, "Power off failed")
        }
    }
}
