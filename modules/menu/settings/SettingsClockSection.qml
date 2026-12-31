import QtQuick
import "../../../config"
import "../../../services"
import "../controls"

CardColumns {
    id: root

    readonly property int _calendarChipW: Math.max(_weekStart.naturalChipWidth, _units.naturalChipWidth)

    SettingsCard {
        title: "Time & date"
        HintText {
            leads: true
            visible: !ShellSettings.barShowClock
            text: "The bar's clock is off in Widgets, so seconds and the date do not show."
        }
        ChoiceChipRow {
            label: "Time format"
            description: "For the clock and every other time Silere shows"
            searchKey: "clock12h"
            currentValue: ShellSettings.clock12h ? "12h" : "24h"
            // keep the focused chip alive as its preview changes
            model: [_time24, _time12]
            QtObject {
                id: _time24
                readonly property string value: "24h"
                readonly property string label: Qt.formatDateTime(DateTime.minuteSample, "HH:mm")
            }
            QtObject {
                id: _time12
                readonly property string value: "12h"
                readonly property string label: Qt.formatDateTime(DateTime.minuteSample, "h:mm AP")
            }
            onChosen: (v) => ShellSettings.clock12h = v === "12h"
        }
        ToggleRow {
            label: "Seconds"
            description: "Adds seconds to the clock on the bar"
            key: "showSeconds"
        }
        ToggleRow {
            label: "Date"
            description: "Adds the date to the clock on the bar"
            key: "clockShowDate"
        }
        CollapsibleSection {
            expanded: ShellSettings.clockShowDate && !Metrics.barVertical
            ChoiceChipRow {
                label: "Date style"
                description: "With or without the day's name"
                searchKey: "compactDate"
                currentValue: ShellSettings.compactDate ? "compact" : "normal"
                model: [_dateNormal, _dateCompact]
                QtObject {
                    id: _dateNormal
                    readonly property string value: "normal"
                    readonly property string label: DateTime.formatDate(DateTime.minuteSample, "ddd") + " "
                        + DateTime.formatDate(DateTime.minuteSample, DateTime.monthDayShortFormat)
                }
                QtObject {
                    id: _dateCompact
                    readonly property string value: "compact"
                    readonly property string label: DateTime.formatDate(DateTime.minuteSample, DateTime.monthDayShortFormat)
                }
                onChosen: (v) => ShellSettings.compactDate = v === "compact"
            }
        }
    }

    SettingsCard {
        title: "Calendar"
        ChoiceChipRow {
            id: _weekStart
            key: "calendarWeekStart"
            chipWidthFloor: root._calendarChipW
            label: "Week starts"
            description: "System follows your language and region"
            model: [
                { value: "monday", label: "Mon" },
                { value: "sunday", label: "Sun" },
                { value: "locale", label: "System" }
            ]
        }
        ToggleRow {
            label: "Week numbers"
            description: "In the calendar and on Home"
            key: "calendarWeekNumbers"
        }
        // where the calendar's events come from: told, not chosen, since khal and its calendars are set up outside
        ControlRow {
            passive: true
            title: "Events"
            searchKey: "row:events"
            valueText: SystemTools.hasKhal ? "khal" : "Off"
            status: SystemTools.hasKhal ? "Pick a day in the calendar to see its events"
                : "Install khal, a calendar program, to see your events in the calendar"
        }
    }

    SettingsCard {
        title: "Forecast"
        ToggleRow {
            label: "Weather"
            // off leaves the Weather service uncreated, so only read it when on
            description: "In the calendar and on Home, from Open-Meteo, for " + (ShellSettings.weatherEnabled && Weather.place.length > 0
                ? Weather.place : "your time zone")
            key: "weatherEnabled"
        }
        CollapsibleSection {
            expanded: ShellSettings.weatherEnabled
            Loader {
                // off leaves the Weather service uncreated
                active: ShellSettings.weatherEnabled
                width: parent.width
                height: item ? item.implicitHeight : 0
                sourceComponent: PlacePicker {}
            }
            ChoiceChipRow {
                id: _units
                key: "weatherUnit"
                chipWidthFloor: root._calendarChipW
                label: "Temperature unit"
                description: "Auto follows your region"
                model: [
                    { value: "auto", label: "Auto" },
                    { value: "c", label: "°C" },
                    { value: "f", label: "°F" }
                ]
            }
            ToggleRow {
                label: "Weather on the bar"
                description: "The temperature " + (Metrics.barVertical ? "under" : "beside") + " the clock, updated every 30 minutes"
                key: "clockShowWeather"
                available: ShellSettings.barShowClock
                dependsNote: "The clock is off in Widgets"
            }
        }
    }
}
