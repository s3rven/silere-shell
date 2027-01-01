pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "TimeZonePlace.js" as TimeZonePlace

// opt in, and on demand only: the calendar and Home ask when they open, an answer serves for
// half an hour, and nothing polls in between unless the bar clock shows it. Open-Meteo needs no account or key
Singleton {
    id: root

    readonly property bool enabled: ShellSettings.weatherEnabled
    readonly property bool fahrenheit: root.fahrenheitFor(ShellSettings.weatherUnit,
        Qt.locale().measurementSystem === Locale.ImperialUSSystem, root._place?.country ?? "")
    readonly property int maxAgeMs: 30 * 60000
    readonly property int timeoutMs: 10000
    readonly property int maxResponseChars: 65536

    property bool loading: false
    property bool failed: false
    property string failure: ""
    readonly property bool hasData: root._fetchedAt > 0
    property int temperature: 0
    property int high: 0
    property int low: 0
    property int code: -1
    property bool isDay: true
    property string place: ""
    // later today from the same answer: four slots three hours apart ({ hour, temp, code, isDay }), empty unless all four are sound
    property var hours: []
    readonly property int hourStep: 3
    readonly property int hourSlots: 4
    // the days after today from the same answer ({ at, high, low, code }), empty unless all of them are sound
    property var days: []
    readonly property int daySlots: 4
    // the unit the shown reading came in: a switch keeps it until the new reading lands
    readonly property string unit: (root.hasData ? root._readingFahrenheit : root.fahrenheit) ? "°F" : "°C"
    readonly property string glyph: root.glyphFor(root.code, root.isDay)
    readonly property string condition: root.conditionFor(root.code)

    property real _fetchedAt: 0
    // how old the reading is, for one that could not be refreshed
    function ageText(nowMs: real): string { return DateTime.agoText(root._fetchedAt, nowMs) }
    property real _triedAt: 0
    property string _fetchedFor: ""
    property bool _readingFahrenheit: false
    // the city picked in Settings, or the time zone's principal one, resolved again when a forecast needs refreshing
    readonly property var chosen: TimeZonePlace.chosen(ShellSettings.weatherPlace)
    property var _place: null
    property bool _discardLookup: false

    // WMO codes: https://open-meteo.com/en/docs#weathervariables
    function conditionFor(code: int): string {
        if (code === 0) return "Clear"
        if (code === 1) return "Mostly clear"
        if (code === 2) return "Partly cloudy"
        if (code === 3) return "Overcast"
        if (code === 45 || code === 48) return "Fog"
        if (code === 51 || code === 53 || code === 55) return "Drizzle"
        if (code === 56 || code === 57) return "Freezing drizzle"
        if (code === 61 || code === 63) return "Rain"
        if (code === 65) return "Heavy rain"
        if (code === 66 || code === 67) return "Freezing rain"
        if (code === 71 || code === 73 || code === 75 || code === 77) return "Snow"
        if (code === 80 || code === 81) return "Showers"
        if (code === 82) return "Heavy showers"
        if (code === 85 || code === 86) return "Snow showers"
        if (code === 95) return "Thunderstorm"
        if (code === 97) return "Heavy thunderstorm"
        if (code === 96 || code === 99) return "Thunderstorm, hail"
        return ""
    }

    function glyphFor(code: int, day: bool): string {
        if (code === 0) return day ? "󰖙" : "󰖔"
        if (code === 1 || code === 2) return day ? "󰖕" : "󰼱"
        if (code === 3) return "󰖐"
        if (code === 45 || code === 48) return "󰖑"
        if (code === 56 || code === 57 || code === 66 || code === 67) return "󰙿"
        if (code === 65 || code === 82) return "󰖖"
        if (code === 51 || code === 53 || code === 55 || code === 61 || code === 63
                || code === 80 || code === 81) return "󰖗"
        if (code === 71 || code === 73 || code === 75 || code === 77) return "󰖘"
        if (code === 85 || code === 86) return "󰼶"
        if (code === 95 || code === 97) return "󰖓"
        if (code === 96 || code === 99) return "󰙾"
        return ""
    }

    // Linux installs default to en_US, so a US measurement locale says little on its own and the forecast city's
    // country decides. A metric locale was set on purpose, and a unit chosen in Settings beats both
    function fahrenheitFor(choice: string, localeImperial: bool, country: string): bool {
        if (choice === "c" || choice === "f") return choice === "f"
        return localeImperial && (country.length === 0 || TimeZonePlace.usesFahrenheit(country))
    }

    function forecastUrl(lat: real, lon: real, fahrenheit: bool): string {
        // two decimals is about a kilometre: precise enough for weather, no more
        return "https://api.open-meteo.com/v1/forecast?latitude=" + lat.toFixed(2)
            + "&longitude=" + lon.toFixed(2)
            + "&current=temperature_2m,weather_code,is_day"
            + "&daily=temperature_2m_max,temperature_2m_min,weather_code,precipitation_probability_max&forecast_days=" + (root.daySlots + 1)
            + "&timezone=auto"
            + "&hourly=temperature_2m,weather_code,is_day,precipitation_probability&forecast_hours=" + (root.hourStep * root.hourSlots + 1)
            + (fahrenheit ? "&temperature_unit=fahrenheit" : "")
    }

    // a reading only counts when every field is a real number; a partial answer keeps the last one
    function parseForecast(data): var {
        const current = data?.current
        const daily = data?.daily
        const values = [current?.temperature_2m, current?.weather_code,
            daily?.temperature_2m_max?.[0], daily?.temperature_2m_min?.[0]]
        if (values.some(v => typeof v !== "number" || !isFinite(v))) return null
        // Open-Meteo defines is_day as 0 or 1 and weather_code as a WMO code
        // missing flags otherwise become daytime, and rounding a code can turn
        // malformed data into a different condition; keep the last good reading
        if ((current.is_day !== 0 && current.is_day !== 1)
                || !Number.isInteger(values[1]) || values[1] < 0 || values[1] > 99
                || root.conditionFor(values[1]).length === 0
                || values[2] < values[3]) return null
        return {
            temperature: Math.round(values[0]),
            code: values[1],
            high: Math.round(values[2]),
            low: Math.round(values[3]),
            isDay: current.is_day !== 0
        }
    }

    // the chance of rain or snow over a slot's hours, rounded to fives as the forecast is no finer; 0 where the answer has
    // none, or too little to take an umbrella for
    readonly property int chanceFloor: 20
    function chanceOf(list, from: int, count: int): int {
        const read = (Array.isArray(list) ? list.slice(from, from + count) : []).filter(v => typeof v === "number" && v >= 0 && v <= 100)
        const most = read.length > 0 ? Math.round(Math.max(...read) / 5) * 5 : 0
        return most >= root.chanceFloor ? most : 0
    }

    // forecast_hours counts from the current hour, so slot n is n steps ahead. All or nothing, like the current
    // reading: a strip with a hole would read as a forecast for the wrong hour
    function parseHours(data, step: int, slots: int): var {
        const h = data?.hourly
        const times = h?.time, temps = h?.temperature_2m, codes = h?.weather_code, days = h?.is_day
        if (![times, temps, codes, days].every(a => Array.isArray(a))) return []
        const out = []
        for (let i = step; out.length < slots && i < times.length; i += step) {
            const m = typeof times[i] === "string" ? /^\d{4}-\d{2}-\d{2}T(\d{2}):00$/.exec(times[i]) : null
            const temp = temps[i], code = codes[i], day = days[i]
            if (!m || typeof temp !== "number" || !isFinite(temp) || !Number.isInteger(code)
                    || root.conditionFor(code).length === 0 || (day !== 0 && day !== 1)) return []
            const at = new Date(Number(times[i].slice(0, 4)), Number(times[i].slice(5, 7)) - 1,
                Number(times[i].slice(8, 10)), Number(m[1])).getTime()
            out.push({ hour: Number(m[1]), at: at, temp: Math.round(temp), code: code, isDay: day === 1,
                chance: root.chanceOf(h.precipitation_probability, i, step) })
        }
        return out.length === slots ? out : []
    }

    // the first hour of the next twelve that turns wet from dry, or dry from wet; null when none does. WMO codes from 51
    // up are all rain, snow or storm
    function nextChange(code: int, hours): var {
        const turn = hours.find(h => (h.code >= 51) !== (code >= 51))
        return !turn ? null : { at: turn.at, hour: turn.hour, wet: turn.code >= 51,
            word: root.wetWord(turn.code >= 51 ? turn.code : code) }
    }
    function wetWord(code: int): string {
        return code >= 95 ? "Thunderstorm" : [56, 57, 66, 67].indexOf(code) >= 0 ? "Freezing rain"
            : code >= 85 || (code >= 71 && code <= 77) ? "Snow" : "Rain"
    }
    property var _change: null
    readonly property bool _turnsWet: root._change?.wet ?? false
    // "Rain from 15:00" or "Rain until 17:00", empty when the sky stays as it is
    readonly property string turn: !root._change || root.failed || root._change.at <= DateTime.minuteSample.getTime() ? ""
        : root._change.word + (root._turnsWet ? " from " : " until ") + root.hourLabel(root._change.hour, ShellSettings.clock12h)
    // the calendar's line, the shorter one for where the longer does not fit
    readonly property string shortLine: root.turn || root.condition
    readonly property string longLine: root.turn.length > 0 && root._turnsWet ? root.condition + " · " + root.turn
        : root.shortLine + (root.place.length > 0 ? " · " + root.place : "")

    // day 0 is today, already the high and low above, so the days start tomorrow; all or nothing, as the hours
    function parseDays(data, slots: int): var {
        const d = data?.daily
        const times = d?.time, highs = d?.temperature_2m_max, lows = d?.temperature_2m_min, codes = d?.weather_code
        if (![times, highs, lows, codes].every(a => Array.isArray(a))) return []
        const out = []
        for (let i = 1; out.length < slots && i < times.length; i++) {
            const m = typeof times[i] === "string" ? /^(\d{4})-(\d{2})-(\d{2})$/.exec(times[i]) : null
            const high = highs[i], low = lows[i], code = codes[i]
            if (!m || [high, low].some(v => typeof v !== "number" || !isFinite(v)) || high < low
                    || !Number.isInteger(code) || root.conditionFor(code).length === 0) return []
            out.push({ at: new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])).getTime(),
                high: Math.round(high), low: Math.round(low), code: code,
                chance: root.chanceOf(d.precipitation_probability_max, i, 1) })
        }
        return out.length === slots ? out : []
    }

    // a failed refresh keeps the last reading, so hours read while online can pass while the strip still shows them;
    // only those still ahead count, by the shell's minute clock
    function upcoming(list, nowMs: real): var {
        return (list || []).filter(h => h.at > nowMs)
    }
    readonly property var upcomingHours: root.upcoming(root.hours, DateTime.minuteSample.getTime())
    // and a kept reading's tomorrow becomes today at midnight
    function daysAhead(list, nowMs: real): var {
        const now = new Date(nowMs)
        const today = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
        return (list || []).filter(d => d.at > today)
    }
    readonly property var upcomingDays: root.daysAhead(root.days, DateTime.minuteSample.getTime())

    // the clock's own format: 21:00, or 9 PM
    function hourLabel(hour: int, twelveHour: bool): string {
        if (!twelveHour) return (hour < 10 ? "0" : "") + hour + ":00"
        return (hour % 12 === 0 ? 12 : hour % 12) + (hour < 12 ? " AM" : " PM")
    }

    function _key(nowMs: real): string {
        return (root.fahrenheit ? "F" : "C") + ":" + Qt.formatDateTime(new Date(nowMs), "yyyy-MM-dd")
    }

    function cacheFresh(fetchedAt: real, fetchedFor: string, nowMs: real): bool {
        const age = nowMs - fetchedAt
        return fetchedAt > 0 && age >= 0 && age < root.maxAgeMs
            && fetchedFor === root._key(nowMs)
    }

    // a time zone change while the shell runs moves the place, and the old city's forecast is no answer
    function forgetMovedPlace(nowOffset: int): bool {
        if (!root._place || root.chosen || root._place.offset === nowOffset) return false
        root._place = null
        root._fetchedAt = 0
        return true
    }

    function request(force: bool): void {
        if (!root.enabled || root.loading) return
        root.forgetMovedPlace(new Date().getTimezoneOffset())
        if (!force && !root.failed && root.cacheFresh(root._fetchedAt, root._fetchedFor, Date.now())) return
        root.loading = true
        root._triedAt = Date.now()
        root._startLookup()
    }

    function _startLookup(): void {
        if (!root.enabled || !root.loading || root._discardLookup || _zoneProc.running) return
        if (!root.chosen) { _zoneProc.running = true; return }
        root._usePlace(root.chosen, new Date().getTimezoneOffset())
        root._fetchForecast()
    }

    function _fail(reason: string): void {
        root.loading = false
        root.failed = true
        root.failure = reason
    }

    // one request at a time, a later one in place of the earlier; anything but a whole answer in time comes back null
    component JsonRequest: Timer {
        id: _request
        property var _xhr: null
        property var _done: null
        interval: root.timeoutMs
        onTriggered: {
            const done = _request._done
            _request.cancel()
            done(null)
        }
        function cancel(): void {
            const xhr = _request._xhr
            _request._xhr = null
            _request.stop()
            if (xhr) xhr.abort()
        }
        function get(url: string, done): void {
            _request.cancel()
            const xhr = new XMLHttpRequest()
            _request._xhr = xhr
            _request._done = done
            xhr.onreadystatechange = function() {
                if (xhr.readyState !== XMLHttpRequest.DONE || _request._xhr !== xhr) return
                _request._xhr = null
                _request.stop()
                let data = null
                if (xhr.status === 200 && xhr.responseText.length <= root.maxResponseChars) {
                    try { data = JSON.parse(xhr.responseText) } catch (e) { data = null }
                }
                done(data)
            }
            xhr.open("GET", url)
            xhr.send()
            _request.restart()
        }
    }
    JsonRequest { id: _forecast }

    // Settings' search for a city, asked once per Enter
    JsonRequest { id: _placeSearch }
    readonly property bool searching: _placeSearch.running
    property string searchNote: ""
    property var found: []
    function searchUrl(name: string): string {
        // the lookup knows names, not "Hamburg, Germany"
        return "https://geocoding-api.open-meteo.com/v1/search?count=5&language=en&name=" + encodeURIComponent(name.split(",")[0].trim())
    }
    function search(name: string): void {
        root.found = []
        root.searchNote = ""
        _placeSearch.get(root.searchUrl(name), data => {
            root.found = root.parsePlaces(data)
            root.searchNote = !data ? "Can't reach Open-Meteo" : root.found.length === 0 ? "No place by that name" : ""
        })
    }
    function forgetSearch(): void {
        _placeSearch.cancel()
        root.found = []
        root.searchNote = ""
    }
    // { label, value } each: the region only where two results would read the same, and the value as Settings keeps it
    function parsePlaces(data): var {
        const rows = (Array.isArray(data?.results) ? data.results : []).filter(r => r && typeof r.name === "string"
            && typeof r.latitude === "number" && typeof r.longitude === "number")
        const word = text => SafeText.singleLineText(String(text ?? "").replace(/\|/g, " "), 40)
        const out = []
        for (const r of rows) {
            const twin = rows.some(o => o !== r && o.name === r.name && o.country_code === r.country_code)
            const label = [word(r.name), twin ? word(r.admin1) : "", word(r.country)].filter(s => s.length > 0).join(", ").slice(0, 80)
            const value = [label, String(r.country_code ?? ""), r.latitude.toFixed(2), r.longitude.toFixed(2)].join("|")
            if (TimeZonePlace.chosen(value) && !out.some(o => o.label === label)) out.push({ label: label, value: value })
        }
        return out
    }

    function _fetchForecast(): void {
        const place = root._place
        const key = root._key(Date.now())
        const fahrenheit = root.fahrenheit
        _forecast.get(root.forecastUrl(place.lat, place.lon, fahrenheit), data => {
            const reading = root.parseForecast(data)
            if (!reading) { root._fail("Can't reach Open-Meteo"); return }
            root.temperature = reading.temperature
            root.code = reading.code
            root.high = reading.high
            root.low = reading.low
            root.isDay = reading.isDay
            root.hours = root.parseHours(data, root.hourStep, root.hourSlots)
            root.days = root.parseDays(data, root.daySlots)
            root._change = root.nextChange(reading.code, root.parseHours(data, 1, root.hourStep * root.hourSlots))
            root._readingFahrenheit = fahrenheit
            root.place = place.name
            root._fetchedFor = key
            root._fetchedAt = Date.now()
            root.failed = false
            root.failure = ""
            root.loading = false
            // a lookup can straddle midnight, or a unit switch, while the reading is watched
            if (key !== root._key(Date.now())) Qt.callLater(root._askIfWatched)
        })
    }

    function _usePlace(found, offset: int): void {
        // two cities can share an offset, including after a move that never changed the clock
        const previous = root._place
        if (previous && (previous.zone !== found.zone || previous.lat !== found.lat
                || previous.lon !== found.lon)) root._fetchedAt = 0
        root._place = { lat: found.lat, lon: found.lon, country: found.country,
            name: found.name ?? TimeZonePlace.placeName(found.zone), zone: found.zone, offset: offset }
    }

    readonly property BoundedProcess _zoneLookup: BoundedProcess {
        id: _zoneProc
        timeoutMs: 5000
        command: ["bash", "-c", TimeZonePlace.script]
        stdout: StdioCollector { id: _zoneOut }
        onExited: code => {
            if (root._discardLookup) {
                root._discardLookup = false
                Qt.callLater(root._startLookup)
                return
            }
            // turning weather off superseded this lookup while it ran
            if (!root.loading) return
            const found = _zoneProc.completedSuccessfully(code)
                ? TimeZonePlace.parseLine(_zoneOut.text) : null
            if (!found) { root._fail("Weather needs a time zone named for a city"); return }
            root._usePlace(found, new Date().getTimezoneOffset())
            root._fetchForecast()
        }
    }

    // the bar's reading has no calendar opening to ask for it; the cache still decides, so this
    // fetches at most every 30 min, and idle skips the night
    Timer {
        id: _barRefresh
        interval: 5 * 60000
        running: root.enabled && ShellSettings.clockShowWeather && ShellSettings.barShowClock
            && !Idle.isIdle
        repeat: true
        triggeredOnStart: true
        onTriggered: root._barTick()
    }
    // a time zone with no city fails the same way every time, so that failure waits as long as an answer would; a
    // network that stalled is worth the next tick
    function _barTick(): void {
        const age = Date.now() - root._triedAt
        if (!root.failed || root._place || age < 0 || age >= root.maxAgeMs) root.request(false)
    }
    // offline is the common failure, and it ends with the connection or a sign-in page clearing, not on the next tick.
    // A wake from suspend reconnects too, holding a reading from before the sleep that the bar's monotonic timer would
    // show for up to five more minutes; the cache decides whether either needs a fetch
    function _networkBack(online: bool): void {
        if (online) root._askIfWatched()
    }
    function _askIfWatched(): void {
        if (_barRefresh.running || CalendarState.open || MenuState.homeActive) root.request(false)
    }
    // the reading on show is another city's; one on its way is too
    onChosenChanged: {
        root._reset()
        root._place = null
        root.place = root.chosen?.name ?? ""
        if (root.enabled) root._askIfWatched()
    }
    onFahrenheitChanged: if (root.hasData) root._askIfWatched()
    Connections {
        target: Network
        function onConnectedChanged() { root._networkBack(Network.connected) }
        function onConnectivityIssueChanged() {
            root._networkBack(Network.connected && Network.connectivityIssue.length === 0)
        }
    }

    // an open calendar asks again at once rather than waiting to be reopened
    onEnabledChanged: {
        if (!root.enabled) root._reset()
        else if (CalendarState.open) root.request(false)
    }
    // first referenced by the calendar's row, which can appear while the calendar is already open
    Component.onCompleted: {
        root.place = root.chosen?.name ?? ""
        if (root.enabled && CalendarState.open) root.request(false)
    }
    function _reset(): void {
        _forecast.cancel()
        root.loading = false
        root.failed = false
        root.failure = ""
        root._fetchedAt = 0
        root._fetchedFor = ""
        root.hours = []
        root.days = []
        root._change = null
        if (_zoneProc.running) {
            root._discardLookup = true
            _zoneProc.running = false
        }
    }
}
