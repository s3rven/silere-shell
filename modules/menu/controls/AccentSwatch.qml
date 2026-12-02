import QtQuick
import Quickshell
import "../../../config"
import "../../common"

Item {
    id: root

    property color  chipColor: Theme.accent
    property bool   active:    false
    property bool   outlined:  false
    property bool   spectrum:  false
    property string name:      ""
    property string accessiblePrefix: ""
    default property alias content: _chip.data

    signal picked()
    signal hoverChanged(string name, bool hovered)

    readonly property bool _canActivate: root.enabled && root.visible
    function _activate(): void { if (root._canActivate) root.picked() }

    implicitWidth: 26
    implicitHeight: 32
    width: implicitWidth
    height: implicitHeight

    Accessible.role: Accessible.RadioButton
    Accessible.name: root.accessiblePrefix.length > 0
        ? root.accessiblePrefix + ": " + root.name : root.name
    Accessible.focusable: root._canActivate
    Accessible.checkable: true
    Accessible.checked: root.active
    Accessible.onPressAction: root._activate()
    KeyboardFocus { interactive: root._canActivate; listNavigation: true; radius: width / 2; onActivated: root._activate() }
    Accessible.onToggleAction: if (!root.active) root._activate()

    HoverHandler {
        id: _h
        enabled: root._canActivate
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: root.hoverChanged(root.name, hovered)
    }
    TapHandler {
        id: _t
        enabled: root._canActivate
        onTapped: {
            root._activate()
        }
    }

    Rectangle {
        id: _chip
        // whole device pixels at a snapped position: on a 26px pitch every other chip sat on a half pixel at 1.25 with one soft side
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        width: Metrics.devicePx(22, _dpr); height: width; radius: width / 2
        antialiasing: true
        color: root.spectrum ? "transparent" : root.chipColor
        // the auto chip and the wallpaper's bases change with the wallpaper while the shell around them fades
        ColorFade on color { rawSource: true }
        readonly property real _dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1
        transform: [
            PixelScale {
                item: _chip
                dpr: _chip._dpr
                factor: _t.pressed ? 0.90 : _h.hovered ? 1.04 : 1.0
                hoverFactor: 1.04
            },
            PixelSnap { item: _chip; dpr: _chip._dpr }
        ]

        // only the custom chip pays for a canvas; the presets stay a flat fill
        Loader {
            anchors.fill: parent
            active: root.spectrum
            sourceComponent: Canvas {
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const r = width / 2
                    // the canvas runs counter-clockwise from its angle: read back, it turns clockwise from the top, as the hue ring
                    const g = ctx.createConicalGradient(r, r, Math.PI / 2)
                    for (let i = 0; i <= 12; i++)
                        g.addColorStop(i / 12, Theme.lchColor(70.8, 38, 360 - i * 30))
                    ctx.fillStyle = g
                    ctx.beginPath()
                    ctx.arc(r, r, r, 0, Math.PI * 2)
                    ctx.fill()
                }
            }
        }

        // a circle is all corner, so Rectangle.border over-weights its whole perimeter
        OutlineBorder {
            radius: width / 2
            outlineWidth: 1
            outlineColor: root.outlined ? Theme.swatchEdge : "transparent"
        }
    }
}
