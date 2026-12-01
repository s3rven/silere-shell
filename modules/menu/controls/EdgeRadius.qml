import QtQuick

// rounds the row at one end of a column its card cannot reach: the choices a volume or brightness row opens sit inside
// that row, so SettingsCard never rounds them, and a selected or hovered fill there poked square past the card's corner
QtObject {
    id: root

    property Item column: null
    // which end of the column meets the card's edge
    property bool top: false
    property real radius: 0

    function _edge(item): var {
        const ch = item ? item.children : []
        for (let n = 0; n < ch.length; n++) {
            const c = ch[root.top ? n : ch.length - 1 - n]
            if (!c || !c.visible || c.height < 0.5) continue
            // known by its inset, never by its radius: reading that would tie this binding to the very value it writes
            if (c.cardInset !== undefined) return c
            // the first thing shown decides: a label or a line at the edge has no fill to round
            return root._edge(c)
        }
        return null
    }

    readonly property Item edge: root._edge(root.column)
    property Item _rounded: null

    function _apply(): void {
        if (root._rounded && root._rounded !== root.edge) {
            root._rounded.topRadius = 0
            root._rounded.bottomRadius = 0
        }
        const edge = root.edge
        root._rounded = edge
        if (!edge) return
        edge.topRadius = root.top ? root.radius : 0
        edge.bottomRadius = root.top ? 0 : root.radius
    }
    onEdgeChanged: root._apply()
    onTopChanged: root._apply()
    onRadiusChanged: root._apply()
    Component.onCompleted: root._apply()
}
