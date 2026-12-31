import QtQuick
import "../../../config"
import "../../../services"
import "../controls"

CardColumns {
    id: root

    readonly property int _chipW: Math.max(_position.naturalChipWidth,
        _shape.naturalChipWidth, _preset.naturalChipWidth)

    SettingsCard {
        title: "On the bar"
        HintText {
            leads: true
            visible: !ShellSettings.barShowMedia
            text: "The media widget is off in Widgets, so these three do not show."
        }
        ToggleRow {
            label: "Cover on the bar"
            description: Metrics.barVertical ? "Shows the album cover instead of a play icon"
                : "Shows the album cover beside the title"
            key: "mediaWidgetCover"
        }
        ToggleRow {
            label: "Artist"
            description: "Shows the artist's name before the title"
            searchKey: "mediaWidgetFormat"
            checked: ShellSettings.mediaWidgetFormat === "artist-title"
            blocked: Metrics.barVertical
            dependsNote: "Only on a top or bottom bar"
            onToggled: nextChecked => ShellSettings.mediaWidgetFormat =
                nextChecked ? "artist-title" : "title"
        }
        ToggleRow {
            label: "Track progress"
            description: Metrics.barVertical ? "A ring round the cover shows how much has played"
                : "A line under the title shows how much has played"
            key: "mediaWidgetHelper"
        }
    }

    // about what plays, on the bar or not
    SettingsCard {
        title: "Playback"
        ToggleRow {
            label: "Spinning record"
            description: "A record beside the cover turns while music plays"
            key: "mediaRecord"
        }
        ToggleRow {
            label: "Pause when headphones disconnect"
            description: "For Bluetooth and USB headphones, not the headphone jack"
            key: "mediaPauseOnDisconnect"
        }
        ToggleRow {
            label: "Cover art from the web"
            description: "Loads covers from the internet; those sites can see what you play"
            key: "mediaRemoteArt"
            available: !SystemTools.ready || Media.remoteArtAvailable
            dependsNote: "Install curl first"
        }
    }

    SettingsCard {
        title: "Visualizer"
        ToggleRow {
            id: _visualizerToggle
            label: "Audio visualizer"
            // what holds it back, if something does
            description: Media.visualizerStatus || "A moving shape on the bar follows the sound"
            key: "mediaProgress"
            available: !SystemTools.ready || Media.cavaAvailable
            dependsNote: !SystemTools.ready ? "Checking"
                : !SystemTools.hasCava ? "Install cava first" : "Runtime unavailable"
        }
        ControlRow {
            visible: Media.visualizerError.length > 0
            title: "Retry visualizer"
            valueText: "Retry"; valueIsAction: true
            onActivated: {
                if (activeFocus) _visualizerToggle.forceActiveFocus(Qt.TabFocusReason)
                Media.retryVisualizer()
            }
        }
        CollapsibleSection {
            expanded: ShellSettings.mediaProgress && Media.cavaAvailable
            ChoiceChipRow {
                id: _position
                key: "mediaVisualizerPosition"
                chipWidthFloor: root._chipW
                label: "Position"
                description: Metrics.barVertical ? "Down the middle of the bar, or along its edge"
                    : "On the media widget, in the middle, or along the bar's edge"
                // a side bar draws Media and Center alike, down its middle: one chip keeps whichever was chosen
                model: Metrics.barVertical ? [
                    { value: ShellSettings.mediaVisualizerPosition === "center" ? "center" : "media", label: "Middle" },
                    { value: "underline", label: "Edge" }
                ] : [
                    { value: "media",     label: "Media widget" },
                    { value: "center",    label: "Middle"       },
                    { value: "underline", label: "Edge"         }
                ]
            }
            ChoiceChipRow {
                id: _shape
                key: "mediaVisualizerStyle"
                chipWidthFloor: root._chipW
                label: "Shape"
                model: [
                    { value: "wave",  label: "Wave" },
                    { value: "bars",  label: "Bars" },
                    { value: "pulse", label: "Pulse" }
                ]
            }
            ChoiceChipRow {
                id: _preset
                key: "mediaVisualizerPreset"
                chipWidthFloor: root._chipW
                label: "Quality"
                description: "Eco saves power, and is always used on battery"
                model: [
                    { value: "eco",      label: "Eco" },
                    { value: "balanced", label: "Balanced" },
                    { value: "smooth",   label: "Smooth" }
                ]
            }
        }
    }
}
