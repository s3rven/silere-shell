import QtQuick
import "../../config"

// the line between two things in a menu, a list or a popup: clear in the middle, gone at both ends
Hairline {
    taper: Metrics.dividerTaper
    color: Theme.menuDivider
}
