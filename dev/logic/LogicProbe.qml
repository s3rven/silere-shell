pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "config"
import "services"
import "modules/common"
import "modules/bar/widgets"
import "modules/bar/widgets/workspaces"
import "modules/menu/controls"
import "modules/menu/settings"
import "modules/notifications"

// What the behaviour checks share: small assertions for logic that a type check or a build cannot see. Each other file in
// this folder is one subject and runs in a shell of its own (dev/test-logic.sh), so keep them free of compositor and hardware
ShellRoot {
    id: root

    // called one after the other, in one turn
    property var checks: []
    // then these, which need time to pass: each calls _next() when it is through
    property var waits: []
    // what the checks started and nobody waited for
    property bool settled: true
    // and what only the end can tell
    function _closing(): void {}

    property int _failures: 0
    property int _checks: 0
    function _check(condition: bool, label: string): void {
        root._checks++
        if (condition) return
        root._failures++
        console.warn("PROBE-FAIL " + label)
    }

    property int _at: 0
    function _next(): void {
        if (root._at < root.waits.length) root.waits[root._at++]()
        else _settle.start()
    }
    Timer {
        id: _settle
        property int looks: 0
        property int still: 0
        interval: 20
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            // a write just out comes back as a reload a moment later, so it has to stay settled for ten looks
            _settle.still = root.settled ? _settle.still + 1 : 0
            if (_settle.still < 10 && ++_settle.looks < 400) return
            _settle.stop()
            root._closing()
            // counted once, in settings.qml, and true everywhere
            if (Motion.layoutGlides !== 0 || Motion.layoutGliding) root._check(false, "a panel glide kept its count")
            console.warn("PROBE-LOGIC " + (root._failures === 0 ? "passed " + root._checks : "failed " + root._failures + "/" + root._checks) + " checks")
            // the harness reads this before it stops the process: Qt.exit starts teardown too early on newer Quickshell
        }
    }
    Component.onCompleted: {
        // the tray apps in here are plain objects, with no address on any bus to ask first
        TrayMenuState.asksFirst = false
        Qt.callLater(() => {
            for (const check of root.checks) check()
            root._next()
        })
    }

    // ids stay in their own file, so these go out by name
    readonly property alias probeAnchor: probeAnchor
    readonly property alias barFixtureHost: barFixtureHost
    readonly property alias drawerContentFactory: drawerContentFactory
    readonly property alias flickableFactory: flickableFactory
    readonly property alias settingsPageFactory: settingsPageFactory
    readonly property alias selectStubFactory: selectStubFactory
    readonly property alias sliderTrackFactory: sliderTrackFactory
    readonly property alias discoveryClock: discoveryClock
    readonly property alias keyboardFixtureFactory: keyboardFixtureFactory
    readonly property alias toggleRowFactory: toggleRowFactory
    readonly property alias foldDisclosureFactory: foldDisclosureFactory
    readonly property alias controlRowFactory: controlRowFactory
    readonly property alias inlineOptionFactory: inlineOptionFactory
    readonly property alias updateStatusFactory: updateStatusFactory
    readonly property alias quickSliderFactory: quickSliderFactory
    readonly property alias smoothGlideFactory: smoothGlideFactory
    readonly property alias boundedProcessFactory: boundedProcessFactory
    readonly property alias processFactory: processFactory
    readonly property alias barLeftFactory: barLeftFactory
    readonly property alias workspaceButtonFactory: workspaceButtonFactory
    readonly property alias workspaceUrgentTickFactory: workspaceUrgentTickFactory
    readonly property alias clockFactory: clockFactory
    readonly property alias brightnessPillFactory: brightnessPillFactory
    readonly property alias workspaceMarkerFactory: workspaceMarkerFactory
    readonly property alias notificationCardFactory: notificationCardFactory
    readonly property alias focusWalkFactory: focusWalkFactory

    ClockDemand {}
    property string _sentInlineReply: ""

    QtObject {
        id: probeAnchor
        property real menuAnchorX: 42
        property real menuAnchorWidth: 26
    }

    // Controls that start hidden need a graphical parent for Qt's effective
    // visibility to update when the probe reveals them.
    Item { id: barFixtureHost }

    Component { id: drawerContentFactory; Item { implicitHeight: 100 } }

    Component {
        id: flickableFactory
        ShellFlickable { width: 100; height: 100; contentWidth: 100; contentHeight: 1000 }
    }

    Component { id: settingsPageFactory; SettingsPage {} }

    Component {
        id: selectStubFactory
        QtObject {
            property bool folded: false
            function _setOpen(next: bool): void { if (!next) folded = true }
        }
    }

    Component { id: sliderTrackFactory; SliderTrack {} }
    TestCase { id: discoveryClock; when: false }

    Component {
        id: keyboardFixtureFactory
        Window {
            id: fixture
            width: 420; height: 360; visible: true
            property int actions: 0
            property alias button: action
            property alias toggle: toggle
            property alias slider: slider
            property alias select: select
            property alias input: input
            ActionButton { id: action; label: "Keyboard action"; onTriggered: fixture.actions++ }
            ActionButton { y: 36; visible: false; label: "Hidden" }
            ActionButton { y: 72; enabled: false; label: "Disabled" }
            ToggleRow { id: toggle; y: 80; width: 400; label: "Keyboard toggle"; onToggled: nextChecked => checked = nextChecked }
            SliderTrack { id: slider; y: 140; width: 300; height: 24; value: 0.25; step: 0.25; onChanged: value => slider.value = value }
            SelectRow { id: select; y: 180; width: 400; label: "Keyboard picker"; model: [{value: 1, label: "First"}, {value: 2, label: "Second"}]; currentValue: 1; onChosen: value => currentValue = value }
            TestCase { id: input; when: false }
        }
    }

    Component { id: toggleRowFactory; ToggleRow { width: 320; label: "Probe toggle" } }
    Component { id: foldDisclosureFactory; Item { property real h: 0; property alias disclosure: _foldDisclosure; Disclosure on h { id: _foldDisclosure } } }
    Component { id: controlRowFactory; ControlRow { width: 320; title: "Probe control" } }
    Component { id: inlineOptionFactory; InlineOptionRow { width: 320; label: "Probe option" } }
    Component { id: updateStatusFactory; UpdateStatusCard { width: 320; title: "Probe update" } }
    Component { id: quickSliderFactory; QuickSlider { width: 320; accessibleName: "Audio" } }
    Component { id: smoothGlideFactory; SmoothGlide { target: 0 } }
    Component { id: boundedProcessFactory; BoundedProcess {} }
    Component { id: processFactory; Process {} }
    Component { id: barLeftFactory; Item { property bool show: true; implicitWidth: 240; implicitHeight: 24 } }
    Component { id: workspaceButtonFactory; WorkspaceButton {} }
    Component { id: workspaceUrgentTickFactory; WorkspaceUrgentTick {} }
    Component { id: clockFactory; Clock { screen: null } }
    Component { id: brightnessPillFactory; BrightnessWidget {} }

    Component {
        id: workspaceMarkerFactory
        WorkspaceMarker {
            style: "gem"
            rowHeight: 24
            cellWidth: 26
            targetX: 0
            shown: true
            inSpecial: false
            urgent: false
            barActive: true
            paging: false
            monitorReady: true
            shiftEnabled: true
        }
    }

    Component {
        id: notificationCardFactory
        NotificationCard {
            notification: ({
                actions: [], hints: ({}), appIcon: "", image: "",
                appName: "Probe", desktopEntry: "", summary: "Probe",
                body: "", urgency: 1, expireTimeout: 5000,
                resident: false, transient: false,
                hasInlineReply: true,
                inlineReplyPlaceholder: "Write a reply",
                sendInlineReply: function(text) { root._sentInlineReply = text }
            })
            notifId: 2147483646
            createdAt: Date.now()
        }
    }

    // two columns whose rows do not line up, over a row across both, as Home and its lists stand
    Component {
        id: focusWalkFactory
        Window {
            id: walkHost
            width: 440; height: 320; visible: true
            property alias input: walkInput
            property alias card: walkCard
            component Stop: Item {
                id: stop
                property bool slides: false
                Accessible.role: stop.slides ? Accessible.Slider : Accessible.Button
                Accessible.name: stop.objectName
                KeyboardFocus { listNavigation: true; adjustable: stop.slides }
            }
            Item {
                id: walkCard
                anchors.fill: parent
                Item {
                    width: 200; height: 200
                    Stop { objectName: "wifi"; width: 200; height: 50; Stop { objectName: "wifi-switch"; x: 150; y: 15; width: 36; height: 20 } }
                    Item {
                        y: 50; width: 200; height: 40
                        Stop { objectName: "mute"; width: 30; height: 40 }
                        Stop { objectName: "level"; slides: true; x: 40; width: 100; height: 40 }
                        Stop { objectName: "level-list"; x: 150; width: 30; height: 40 }
                    }
                    Stop { objectName: "grip"; readonly property bool ownArrows: true; y: 90; width: 200; height: 30 }
                    Item {
                        y: 120; width: 200; height: 40
                        Stop { objectName: "narrow"; x: 170; width: 30; height: 40 }
                    }
                    // the last row stands lower than anything beside it
                    Stop { objectName: "power"; y: 160; width: 200; height: 40 }
                }
                Item {
                    x: 220; width: 200; height: 190
                    Stop { objectName: "net-1"; width: 200; height: 34 }
                    Stop { objectName: "net-2"; y: 34; width: 200; height: 34 }
                    Repeater {
                        model: 3
                        Stop { required property int index; objectName: "tile-" + index; x: index * 66; y: 80 + index * 3; width: 66; height: 50 }
                    }
                    Stop { objectName: "net-3"; y: 146; width: 200; height: 44 }
                }
                Stop { objectName: "player"; y: 230; width: 420; height: 50 }
            }
            TestCase { id: walkInput; when: false }
        }
    }

    function _findTrayNode(item, predicate): var {
        if (!item) return null
        if (predicate(item)) return item
        const children = item.children || []
        for (let i = 0; i < children.length; i++) {
            const found = root._findTrayNode(children[i], predicate)
            if (found) return found
        }
        return null
    }

    function _notificationExpiryTimer(card): var {
        const objects = card.data
        for (let i = 0; i < objects.length; i++)
            if (objects[i].fullInterval !== undefined) return objects[i]
        return null
    }
}
