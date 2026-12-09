pragma ComponentBehavior: Bound

import QtQuick
import "../../services"

Loader {
    id: root

    required property FloatingPopupCard card

    active: (card.open || card.drawn) && ShellSettings.barShadow
    // the surface, which grows out of the widget ahead of the content
    anchors.fill: card.surface
    opacity: card.surface.opacity
    z: -1
    // this is a sibling of the card, so transforms are not inherited. Mirror the card's motion or its shadow visibly lags at the final geometry
    transform: [
        Translate { x: root.card.motionTranslateX; y: root.card.motionTranslateY },
        Scale {
            origin.x: root.card.motionOriginX
            origin.y: root.card.motionOriginY
            xScale: root.card.motionScaleX
            yScale: root.card.motionScaleY
        }
    ]
    sourceComponent: FloatingShadow {
        hollow: root.card.color.a < 0.999
        radius: root.card.surface.radius
        atBottom: root.card.barBottom
    }
}
