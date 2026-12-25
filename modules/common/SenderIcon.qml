import QtQuick
import "../../config"

// a notification's sender: the icon it sent, the installed app's when that one is gone, and its initial when there is
// neither
Rectangle {
    id: root

    property real side: 16
    property string primary: ""
    property string fallback: ""
    property string initial: ""
    property color ink: Theme.menuTextDetail
    // held at its 100% size: the small tile stays 16 px, as the icon does
    property real initialSize: Math.min(Settings.fontMicro, Settings.fontSizeBase - 3)

    // not while loading: a first decode takes a frame or two, and the initial flashed in before the icon
    readonly property bool _initialShown: _icon.status === Image.Null || _icon.status === Image.Error
    // a deleted temp icon is still a valid path, so only the load failing reveals it
    property bool _fellBack: false
    onPrimaryChanged: root._fellBack = false

    width: root.side
    height: root.side
    radius: Math.round(Theme.radiusField * 2 / 3)
    // the initial gets a tile of its own; bare, a lone dim letter reads as a missing glyph
    color: root._initialShown ? Theme.withAlpha(Theme.subtext, 0.12) : "transparent"

    ShellText {
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        objectName: "notification-initial"
        visible: root._initialShown
        text: root.initial
        color: root.ink
        font.pixelSize: root.initialSize
        font.weight: Font.DemiBold
    }

    ShellIcon {
        id: _icon
        anchors.fill: parent
        side: root.side
        asyncSource: root._fellBack ? root.fallback : root.primary
        onStatusChanged: if (status === Image.Error && root.fallback.length > 0 && root.fallback !== root.primary)
            root._fellBack = true
    }
}
