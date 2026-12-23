import QtQuick
import Quickshell
import "../../../config"
import "../../../services"
import "../../common"

// one look as a small desktop: the bar on its own edge with its size, corners, tone and glass, and a menu under it
Item {
    id: root

    property string name: ""
    // null for the tile that saves
    property var values: null
    property bool active: false
    property bool removable: false
    property bool armed: false
    property string glyph: ""
    property int previewHeight: 60

    signal picked()
    signal removeRequested()

    readonly property bool _canActivate: root.enabled && root.visible
    readonly property bool _hot: _hover.hovered || root.activeFocus
    function _activate(): void { if (root._canActivate) root.picked() }

    implicitHeight: root.previewHeight + 4 + Metrics.snap4Up(_name.implicitHeight + 4)
    height: implicitHeight

    Accessible.role: root.values ? Accessible.RadioButton : Accessible.Button
    Accessible.name: root.values ? "Look: " + root.name : root.name
    Accessible.description: root.removable ? "Delete removes it" : ""
    Accessible.focusable: root._canActivate
    Accessible.checkable: root.values !== null
    Accessible.checked: root.active
    Accessible.onPressAction: root._activate()
    Accessible.onToggleAction: if (!root.active) root._activate()
    KeyboardFocus {
        interactive: root._canActivate
        listNavigation: true
        radius: Theme.radiusInline
        ringHeight: root.previewHeight
        onActivated: root._activate()
    }
    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Delete || !root.removable) return
        event.accepted = true
        root.removeRequested()
    }

    HoverHandler {
        id: _hover
        enabled: root._canActivate
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        id: _tap
        enabled: root._canActivate
        // the remove button lies on the tile, and its tap reaches both
        onTapped: eventPoint => {
            if (!_remove.visible || !_remove.contains(_remove.mapFromItem(root, eventPoint.position))) root._activate()
        }
    }

    Rectangle {
        id: _face
        readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
        width: Metrics.devicePx(root.width, _dpr)
        height: Metrics.devicePx(root.previewHeight, _dpr)
        transform: PixelSnap { item: _face; dpr: _face._dpr }
        radius: Theme.radiusInline
        antialiasing: true
        clip: true
        color: Theme.menuControl

        Loader {
            anchors.fill: parent
            active: root.values !== null
            sourceComponent: Item {
                id: _desk
                readonly property var v: root.values
                // a look saved by hand can lack a key: it leaves that one as it is
                function _of(key: string): var { return _desk.v[key] ?? ShellSettings[key] }
                readonly property bool _neutral: _desk._of("neutralTheme")
                readonly property color _tone: _desk._neutral
                    ? (Theme.tones[_desk._of("baseTone")] ?? Theme.tones.black).background
                    : Theme.mix(MatugenTheme.background, Theme.depthSink,
                        Theme.paletteLight ? 0 : Theme.depths[_desk._of("matugenDepth")] ?? 0)
                readonly property color _accent: _desk._neutral && !_desk._of("neutralAccentAuto")
                    ? _desk._of("neutralAccent") : Theme.wallpaperAccent
                readonly property color _ink: Theme.text
                // the sizes are too small to read at the tile's real scale, so they are drawn a few times larger
                readonly property real _k: 0.28
                readonly property bool _floating: _desk._of("barFloating")
                readonly property real _radius: (_desk._floating ? _desk._of("barRadius") : Theme.radiusPanel) * _desk._k
                readonly property real _barRadius: _desk._floating ? _desk._radius : 0
                readonly property real _thick: _desk._of("barHeight") * _desk._k
                readonly property real _gap: _desk._floating ? _desk._of("barGap") * _desk._k : 0
                readonly property real _length: _desk._floating ? _desk._of("barWidth") : 1
                readonly property color _line: Theme.withAlpha(_desk._ink, 0.16 * _desk._of("outlineStrength"))
                readonly property bool _side: Metrics.barVertical

                Rectangle {
                    anchors.fill: parent
                    radius: _face.radius
                    antialiasing: true
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Theme.mix(Theme.surface, _desk._accent, 0.42) }
                        GradientStop { position: 1; color: Theme.mix(Theme.surface, _desk._accent, 0.12) }
                    }
                }
                Rectangle {
                    id: _bar
                    readonly property real _along: Math.round((_desk._side ? parent.height : parent.width) * _desk._length)
                    width: _desk._side ? _desk._thick : _along
                    height: _desk._side ? _along : _desk._thick
                    x: !_desk._side ? (parent.width - width) / 2
                        : Metrics.barOnRight ? parent.width - width - _desk._gap : _desk._gap
                    y: _desk._side ? (parent.height - height) / 2
                        : Metrics.barAtBottom ? parent.height - height - _desk._gap : _desk._gap
                    // flush with the edge, its outer corners are the screen's
                    radius: Math.min(_desk._barRadius, Math.min(width, height) / 2)
                    antialiasing: true
                    color: Theme.withAlpha(_desk._tone, _desk._of("barOpacity"))
                    border.width: _desk._of("barBorderVisible") ? 1 : 0
                    border.color: Theme.withAlpha(_desk._ink, 0.10 * _desk._of("barLineStrength"))

                    Rectangle {
                        width: 4; height: 4; radius: 2
                        color: _desk._accent
                        x: _desk._side ? (parent.width - width) / 2 : 6
                        y: _desk._side ? 6 : (parent.height - height) / 2
                    }
                    Rectangle {
                        width: _desk._side ? 4 : 12; height: 2; radius: 1
                        color: Theme.withAlpha(_desk._ink, 0.70)
                        x: _desk._side ? (parent.width - width) / 2 : parent.width - width - 6
                        y: _desk._side ? parent.height - 8 : (parent.height - height) / 2
                    }
                }
                Rectangle {
                    id: _menu
                    readonly property real _off: 3
                    width: Math.round(parent.width * 0.36)
                    height: Math.round(parent.height * 0.48)
                    x: !_desk._side ? _bar.x : Metrics.barOnRight ? _bar.x - width - _off : _bar.x + _bar.width + _off
                    y: _desk._side ? _bar.y : Metrics.barAtBottom ? _bar.y - height - _off : _bar.y + _bar.height + _off
                    radius: Math.min(_desk._radius, height / 2)
                    antialiasing: true
                    color: Theme.withAlpha(_desk._tone,
                        _desk._of("popupMatchBarOpacity") ? Math.max(_desk._of("barOpacity"), 0.6) : 1)
                    border.width: 1
                    border.color: _desk._line

                    Column {
                        x: 5; y: 6
                        spacing: 4
                        Repeater {
                            model: 3
                            Rectangle {
                                required property int index
                                width: [0.62, 0.44, 0.54][index] * _menu.width; height: 2; radius: 1
                                color: index === 0 ? _desk._accent : Theme.withAlpha(_desk._ink, 0.32)
                            }
                        }
                    }
                }
            }
        }

        ShellText {
            anchors.centerIn: parent
            visible: root.values === null
            text: root.glyph
            color: root._hot ? Theme.text : Theme.menuTextDetail
            font.pixelSize: Settings.fontSize + 4
            ColorFade on color {}
        }

        Rectangle {
            anchors.fill: parent
            radius: _face.radius
            antialiasing: true
            color: Theme.withAlpha(Theme.text, _tap.pressed ? 0.10 : _hover.hovered ? 0.05 : 0)
            ColorFade on color {}
        }
        OutlineBorder {
            radius: _face.radius
            outlineWidth: root.active ? 2 : 1
            outlineColor: root.active ? Theme.accent : root._hot ? Theme.menuControlLineHot : Theme.menuControlLine
            ColorFade on outlineColor {}
        }
    }

    IconButton {
        id: _remove
        anchors.right: _face.right
        anchors.top: _face.top
        anchors.margins: 4
        visible: root.removable && (root._hot || root.armed || activeFocus)
        buttonSize: 20
        glyphPixelSize: Settings.fontCaption
        glyph: root.armed ? "󰆴" : "󰅖"
        accentColor: root.armed ? Theme.error : Theme.accent
        accessibleName: root.armed ? "Confirm removing " + root.name : "Remove " + root.name
        onTriggered: root.removeRequested()
    }

    ShellText {
        id: _name
        anchors.top: _face.bottom
        anchors.topMargin: 6
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: root.armed ? "Remove?" : root.name
        elide: Text.ElideRight
        color: root.armed ? Theme.inkFor(Theme.error) : root.active || root._hot ? Theme.text : Theme.menuTextDetail
        font.pixelSize: Settings.fontCaption
        font.weight: root.active ? Font.DemiBold : Font.Normal
        ColorFade on color {}
    }
}
