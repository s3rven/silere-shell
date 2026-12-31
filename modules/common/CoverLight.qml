import QtQuick
import "../../config"
import "../../services"

// the light a cover casts on the surface round it: its own colours, spilling past its edges and gone within `reach`.
// Still while the cover is: the two pictures a cover fades between lend it their sources and their opacity
ShaderEffect {
    id: root

    required property Image pictureA
    required property Image pictureB
    // where the picture sits in this item
    required property rect frame
    // to the sides, then up and down, no further than the item goes, where it would end in a line
    property vector3d reach: Qt.vector3d(root.frame.x, root.frame.y, root.height - root.frame.y - root.frame.height)
    // the picture is a disc, and so is its light
    property bool round: false
    readonly property real rounded: root.round ? 1 : 0
    property real strength: Theme.paletteLight ? 0.22 : 0.28

    readonly property bool _aOnTop: root.pictureA.z >= root.pictureB.z
    readonly property Copy next: root._aOnTop ? _a : _b
    readonly property Copy last: root._aOnTop ? _b : _a
    readonly property real over: (root._aOnTop ? root.pictureA : root.pictureB).opacity
    readonly property real under: (root._aOnTop ? root.pictureB : root.pictureA).opacity
    readonly property size extent: Qt.size(root.width, root.height)
    readonly property vector4d box: Qt.vector4d(root.frame.x, root.frame.y, root.frame.width, root.frame.height)
    readonly property size nextGrain: root.next.grain
    readonly property size lastGrain: root.last.grain

    readonly property bool lit: Math.max(root.over, root.under) > 0.01 && !ShellSettings.highContrast
    visible: root.lit
    fragmentShader: Qt.resolvedUrl("shaders/light.frag.qsb")

    // a dozen pixels are all it takes, and the shader reads nothing finer
    component Copy: Image {
        visible: false
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(12, 12)
        readonly property size grain: Qt.size(Math.max(1, implicitWidth), Math.max(1, implicitHeight))
    }
    Copy { id: _a; source: root.pictureA.source }
    Copy { id: _b; source: root.pictureB.source }
}
