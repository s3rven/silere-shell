import QtQuick

// while active, every PixelSnap keeps the offset it has and measures again when the last hold ends. Each one reads all its
// ancestors' x and y, so a surface that moves its content by either had every one on it measured again on each frame
QtObject {
    id: root

    property bool active: false
    property bool _counted: false
    function _sync(): void {
        if (root.active === root._counted) return
        root._counted = root.active
        Motion.layoutGlides += root._counted ? 1 : -1
    }
    onActiveChanged: root._sync()
    Component.onCompleted: root._sync()
    // one torn down mid-move must not leave every PixelSnap holding
    Component.onDestruction: if (root._counted) {
        root._counted = false
        Motion.layoutGlides--
    }
}
