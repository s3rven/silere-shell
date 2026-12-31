pragma Singleton

import QtQuick
import Quickshell
import "../services"

Singleton {
    id: root

    // an arm-then-confirm row must reject the second half of a double-click; not a Motion
    // token because every one of those returns 0 under reduce motion, which would re-arm the trap
    readonly property int confirmGuardMs: 400
    readonly property int glyphSlotWidth: Math.max(18,
        Settings.iconSize + (ShellSettings.uiScale > 1.15 ? 6 : 0))
    // rows read at arm's length: the room they share once their card says `ample`. A switch, a slider and a choice
    // all end on the same line at the right, and every slider is one width with its value in one slot
    readonly property int amplePad: 20
    readonly property int ampleGap: 16
    readonly property int ampleRowH: rowHeightFor(56)
    readonly property int ampleControlH: rowHeightFor(32)
    readonly property int ampleSliderW: 240
    readonly property int ampleSliderH: 28
    readonly property int ampleValueW: snap4Up(48 * typeGain)
    // what the type gained over UI scale 1.0: a width that holds text grows by it, or it holds less text at 150%
    readonly property real typeGain: Math.max(1, Settings.fontSize / Math.max(1, Settings.fontSizeBase))
    readonly property int menuTypeGain: root.snap4(
        13 * 0.6 * Math.max(0, Settings.fontSize - Settings.fontSizeBase))
    readonly property int menuContentGrowth: root.snap4Up(
        388 * Math.max(0, ShellSettings.uiScale / 1.15 - 1))
    // a row whose icon stands in a square: the square, the room round it, and where the row ends
    readonly property int wellSide: snap4(36 * typeGain)
    readonly property int dividerTaper: 40
    readonly property int wellPad: 12
    readonly property int wellTrail: 16
    readonly property int wellTextX: 2 * wellPad + wellSide
    // a smaller row's icon has no square: it stands under the middle of the ones that do, its words under theirs
    readonly property int wellGlyphX: wellPad + Math.floor((wellSide - glyphSlotWidth) / 2)
    readonly property int wellGlyphGap: wellTextX - wellGlyphX - glyphSlotWidth
    readonly property int choiceRowH: rowHeightFor(40)
    // a dropdown and Quick Actions, one width: a network's name, its state and a switch on one line
    readonly property int popupW: Math.max(360, snap4(360 * Settings.fontSize / 12))

    function widgetGapFor(compact: bool): int {
        return compact ? Math.max(3, Math.round(ShellSettings.barSpacing * 0.5))
                       : ShellSettings.barSpacing
    }

    // the divider owns the whole span between two widgets, not gap + mark + gap; twice the gap, so a
    // group break reads wider than the plain gap inside a group at every spacing
    function dividerSpanFor(compact: bool): int {
        const gap = widgetGapFor(compact)
        return compact ? Math.max(9, 2 * gap + 2)
                       : Math.max(14, 2 * gap + 6)
    }

    function titleGapFor(compact: bool): int {
        return Math.max(compact ? 6 : 9, widgetGapFor(compact))
    }

    function barLayoutWidth(left: real, center: real, right: real,
            hasCenter: bool, gap: real, centerInGap: bool): real {
        if (!hasCenter) return left + right + gap
        return center + (centerInGap ? left + right : 2 * Math.max(left, right)) + 2 * gap
    }

    // screen centring must clear both side zones, not their sum
    function barTextFit(left, center, right, hasCenter: bool,
            capacity: real, gap: real, centerInGap: bool): real {
        let scale = 1
        function constrain(fixed, flexible) {
            if (flexible > 0) scale = Math.min(scale, (capacity - fixed) / flexible)
        }
        if (!hasCenter || centerInGap) {
            constrain(left.fixed + center.fixed + right.fixed + gap * (hasCenter ? 2 : 1),
                left.flexible + center.flexible + right.flexible)
        } else {
            constrain(2 * left.fixed + center.fixed + 2 * gap, 2 * left.flexible + center.flexible)
            constrain(2 * right.fixed + center.fixed + 2 * gap, 2 * right.flexible + center.flexible)
        }
        return Math.max(0, Math.min(1, scale))
    }

    // a side zone's text answers for its own half only: the far side may have cut the centre below what this one asked of it
    function barSideTextFit(side, center, centerFit: real, hasCenter: bool,
            capacity: real, gap: real, centerInGap: bool): real {
        if (!hasCenter || centerInGap || side.flexible <= 0) return centerFit
        const room = (capacity - center.fixed - centerFit * center.flexible) / 2 - gap - side.fixed
        return Math.max(centerFit, Math.min(1, room / side.flexible))
    }

    function pillPadFor(compact: bool): int { return compact ? 2 : 5 }

    // a visualizer stands on the bar's bottom rim instead of painting over it, or the translucent stroke vanishes
    // behind every bar; one device px, only where a line runs along that edge (a docked bottom bar draws its on top)
    function visualizerLiftFor(dpr: real): real {
        const top = !root.barAtBottom
        const rim = ShellSettings.barBorderVisible && (ShellSettings.barFloating || top)
            || ShellSettings.underlineGlow && top
        return rim && dpr > 0 ? 1 / dpr : 0
    }
    function pillGapFor(compact: bool): int { return compact ? 3 : 5 }

    function hoverRadiusFor(size: real): real {
        return Math.max(3, Math.min(size / 2, ShellSettings.barRadius))
    }

    // grows with the text, or a large date runs into the time
    function clockDateGapFor(compact: bool): int { return Math.round((compact ? 6 : 8) * ShellSettings.uiScale) }

    // a proportional cap alone lets one client own an ultrawide bar
    function windowTitleWidthFor(compact: bool): int {
        return Math.round((compact ? 280 : 420) * ShellSettings.uiScale)
    }

    // 4px multiples land on whole physical px at 1.25/1.5/1.75/2, not at 1.6; grows only with the font
    function rowHeightFor(design: real): int {
        return 4 * Math.ceil((design
            + Math.max(0, Settings.capHeight - Settings.capHeightBase)) / 4)
    }

    // same grid, for edges rather than rows: a span off the 4px grid puts its two borders on
    // opposite sub-pixel phases, and the one that lands on a half output px rasterizes twice as wide
    function snap4(v: real): int     { return 4 * Math.round(v / 4) }
    function snap4Up(v: real): int   { return 4 * Math.ceil(v / 4) }
    function snap4Down(v: real): int { return 4 * Math.floor(v / 4) }

    // whole device pixels: a 14px knob is 17.5 at 1.25 and fringes on every edge; unchanged at 1x and 2x
    function devicePx(v: real, dpr: real): real {
        return dpr > 0 ? Math.round(v * dpr) / dpr : v
    }

    // an edge moved by part of a device pixel splits its outline across two; under half a pixel rounds to no move
    function pixelScale(size: real, scale: real, dpr: real): real {
        if (size <= 0 || dpr <= 0) return 1
        return 1 + 2 * Math.round((scale - 1) * size / 2 * dpr) / (dpr * size)
    }

    // a nested submenu keeps the side its parent opened to while it fits there, instead of turning back over the menu
    function flyoutX(origin: real, rowWidth: real, popupWidth: real, screenWidth: real, preferLeft: bool): real {
        const right = origin + rowWidth + 4
        const left = origin - popupWidth - 4
        const fitsRight = right + popupWidth <= screenWidth - 4
        const target = (preferLeft ? left >= 4 || !fitsRight : !fitsRight) ? left : right
        return Math.max(4, Math.min(target, screenWidth - popupWidth - 4))
    }

    function historyViewportFor(available: real, wanted: real): int {
        const limit = Math.max(1, snap4Down(available))
        return Math.min(limit, Math.max(rowHeightFor(416),
            Math.min(rowHeightFor(640), snap4Up(Math.max(0, wanted)))))
    }

    // fixed icon cell: Nerd glyph ink spans 0.64-1.08x the px size, so a natural-width slot shoves the row on every glyph swap
    function iconCellFor(pixelSize: int): int { return Math.ceil(pixelSize * 1.1) }

    readonly property int workspaceContentGap: 4
    readonly property int workspaceLineInset: 5
    function workspaceOverflowWidthFor(count: int, iconSize: int): int {
        return count > 0 ? Math.max(iconSize, Settings.fontCaption * 2) : 0
    }

    // one height for every bar capsule, focus ring and workspace cell, on the menu rows' grid
    readonly property int barRowHeight: rowHeightFor(24)
    readonly property int barHeight: Math.max(ShellSettings.barHeight, root.barRowHeight + 4)

    // how far the bar surface sits from the screen edge; every surface that hugs the bar derives from this,
    // so bar geometry has one definition instead of a copy per popup
    readonly property int barEdgeInset: ShellSettings.barFloating ? ShellSettings.barGap : 0
    // bar widgets stand this far past the surface on both sides, into that gap, so a click thrown at the screen edge lands
    // (Fitts). Whatever a widget draws against its own top or bottom sits this far in
    readonly property int barWidgetReach: barEdgeInset
    readonly property bool barAtBottom: ShellSettings.barPosition === "bottom"
    // a side bar runs down the left or right edge: its thickness is barHeight, its length barWidth of the screen's height
    readonly property bool barVertical: ShellSettings.barPosition === "left" || ShellSettings.barPosition === "right"
    readonly property bool barOnRight: ShellSettings.barPosition === "right"
    readonly property int sideDetailRoom: root.snap4Up(360 * root.typeGain)

    // where an item sits along the bar, in window coordinates: x on a top or bottom bar, y on a side bar
    function barAlong(item, lx: real, ly: real): real {
        if (!item) return NaN
        const p = item.mapToItem(null, lx, ly)
        return root.barVertical ? p.y : p.x
    }
    // an item's centre along the bar, and its length there: what a popup opened from it grows out of
    function barAnchorOf(item): real { return item ? root.barAlong(item, item.width / 2, item.height / 2) : NaN }
    function barSpanOf(item): real { return item ? (root.barVertical ? item.height : item.width) : 0 }

    // a floating bar's gap to each screen side. On the 4px grid, and never under the edge gap, or a full-width bar presses its rounded corners into the screen sides
    function barSideGap(screenWidth: real): int {
        if (!ShellSettings.barFloating) return 0
        return Math.max(4 * Math.round(screenWidth * (1.0 - ShellSettings.barWidth) / 8),
            4 * Math.ceil(ShellSettings.barGap / 4))
    }

    // a crowded bar grows past its width by narrowing the gaps (Bar.surfaceWidth); cards keep to the ends it has
    property var _grownSideGaps: ({})
    function setGrownSideGap(name: string, gap: int): void {
        if (name.length === 0 || (root._grownSideGaps[name] ?? -1) === gap) return
        const next = Object.assign({}, root._grownSideGaps)
        if (gap < 0) delete next[name]
        else next[name] = gap
        root._grownSideGaps = next
    }
    function barSideGapOn(screen, screenWidth: real): int {
        const grown = screen ? root._grownSideGaps[screen.name] : undefined
        return Math.min(root.barSideGap(screenWidth), grown ?? Infinity)
    }

    // a side bar leaves the top and bottom edges to the screen
    function popupClearance(extraGap: real): real {
        return root.barVertical ? Math.max(6, extraGap)
            : root.barEdgeInset + root.barHeight + Math.max(0, extraGap)
    }
    // what a surface held against the left or right screen edge keeps clear of a side bar there
    function barSideClearanceOn(screen, right: bool, extraGap: real): real {
        return root.barVertical && root.barOnRight === right && root.barPresent(screen)
            ? root.barEdgeInset + root.barHeight + Math.max(0, extraGap) : 0
    }

    // nothing to clear on a screen with the bar off; a null screen is still settling, so it keeps the full clearance
    function barPresent(screen): bool {
        return !screen || (Monitors.barEnabled(screen) && !Monitors.barsHidden)
    }

    function popupClearanceOn(screen, extraGap: real): real {
        return root.barPresent(screen) ? root.popupClearance(extraGap) : Math.max(6, extraGap)
    }

    // takes the clearance, not the gap: a surface that animates its own inset must pass the live value.
    // snapped like every width: an unsnapped y puts the card's two horizontal edges on different
    // output-pixel phases, so one hairline rasterizes heavier than the other. The gap absorbs it
    function popupY(windowHeight: real, popupHeight: real, atBottom: bool, edge: real): real {
        // snap the anchored edge once. A live height carries fractional pixels during a resize; snapping y itself made the bottom edge jump by 4 px
        return atBottom ? snap4Down(windowHeight - edge) - popupHeight : snap4Up(edge)
    }

    // keep the centred item in the span between the end zones when one end takes more room
    function centeredSpanStart(axis: real, span: real, freeStart: real, freeEnd: real): int {
        return Math.round(Math.max(freeStart, Math.min(axis - span / 2, freeEnd - span)))
    }

    // the track title sizes to its text and marquees past this; a reserved slot left the pill
    // padded out on short titles and dragged the visualiser along with it
    readonly property int mediaTrackWidth: Math.round(160 * ShellSettings.uiScale)
    function mediaTrackWidthFor(compact: bool): int {
        return compact ? Math.round(120 * ShellSettings.uiScale) : root.mediaTrackWidth
    }
}
