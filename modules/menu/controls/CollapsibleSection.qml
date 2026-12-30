import QtQuick
import "../../../config"

Item {
    id: root

    property bool expanded: true
    property bool ample: parent?.ample === true
    property bool wells: parent?.wells === true
    // set on both halves of a mode swap so the card height stays monotonic
    property bool symmetric: false
    default property alias rows: _content.data
    // flips once per toggle, so divider and corner discovery never rereads the animated height. It follows the
    // height, not expanded: a folding section is still on screen, and the row above rounded off and lost its
    // divider at the click while the rows below were still sliding away
    readonly property bool layoutPresent: height > 0.5

    readonly property bool isRadiusGroup: true
    readonly property Item radiusColumn: _content
    readonly property bool suppressDividerAbove: {
        const ch = _content.children
        for (let i = 0; i < ch.length; i++) {
            const c = ch[i]
            if (c && c.visible && c.height > 0.5) return (c.suppressDividerAbove ?? false)
        }
        return false
    }

    // it has been open: rows that may never show wait for it, `model: _fold.used ? ... : []`
    property bool used: false

    width:   parent ? parent.width : 0
    height:  expanded ? _content.implicitHeight : 0
    clip:    true
    enabled: expanded
    visible: expanded || height > 0.5

    // built open, its rows can still arrive frames later (a Repeater in a page built asynchronously): they land with the
    // page instead of unfolding into it. A toggle, or the page settling, gives the fold back its motion
    property bool _bornOpen: false
    Component.onCompleted: if (root.expanded) { root.used = true; root._bornOpen = true; _bornSettle.start() }
    onExpandedChanged: { if (root.expanded) root.used = true; _bornSettle.stop(); root._bornOpen = false }
    Timer {
        id: _bornSettle
        interval: 500
        onTriggered: root._bornOpen = false
    }

    Disclosure on height { id: _fold; symmetric: root.symmetric; gate: _fold._geometryReady && !root._bornOpen }

    Column {
        id: _content
        readonly property bool ample: root.ample
        readonly property bool wells: root.wells
        width: parent.width

        y: 0
        opacity: root.expanded ? 1.0 : 0.0
        // match the height's timing and curve both ways: an accelerating fade kept the rows nearly opaque while
        // the decelerating fold cut them off. A symmetric pair shares one curve so its opacities sum to 1
        MotionBehavior on opacity {
            id: _contentFade
            NumberAnimation {
                duration: root.symmetric || _contentFade.targetValue > 0.5
                    ? Motion.medium : Motion.fast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.symmetric || _contentFade.targetValue > 0.5
                    ? Motion.emphasizedDecel : _fold.exitCurve
            }
        }
    }

    RowDividers {
        column: _content
        indent: root.wells ? Metrics.wellTextX : Metrics.amplePad
        trailing: root.wells ? Metrics.wellTrail : indent
    }
}
