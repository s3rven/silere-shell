.pragma library

// the system time zone's principal city, read from the tz database's own tables: the
// place is coarse, but nothing leaves the machine to find it. Prints "<ISO 6709>\t<zone>\t<countries>"
var script =
    // $1 and $2 stand in for the system zone and its tables, for the checks
    "tz=\"${1:-}\"; d=\"${2:-/usr/share/zoneinfo}\"; " +
    "[ -z \"$tz\" ] && tz=\"$(timedatectl show -p Timezone --value 2>/dev/null)\"; " +
    "[ -z \"$tz\" ] && tz=\"$(readlink -f /etc/localtime 2>/dev/null | sed -n 's#.*/zoneinfo/##p')\"; " +
    "[ -z \"$tz\" ] && [ -r /etc/timezone ] && tz=\"$(cat /etc/timezone)\"; " +
    "tz=\"${tz#posix/}\"; tz=\"${tz#right/}\"; [ -z \"$tz\" ] && exit 0; " +
    // the zone as named comes first: Europe/Stockholm is a link to Europe/Berlin since tzdata 2022b, and
    // zone.tab still gives it its own city. Only a zone neither table lists, like Asia/Calcutta, follows its link
    "for _ in 1 2 3 4; do " +
    "  for f in \"$d/zone1970.tab\" \"$d/zone.tab\"; do " +
    "    [ -r \"$f\" ] || continue; " +
    "    c=\"$(awk -v z=\"$tz\" 'BEGIN{FS=OFS=\"\\t\"} $0 !~ /^#/ && $3==z {print $2, z, $1; exit}' \"$f\")\"; " +
    "    [ -n \"$c\" ] && { printf '%s\\n' \"$c\"; exit 0; }; " +
    "  done; " +
    "  l=\"$(awk -v z=\"$tz\" '$1==\"L\" && $3==z {print $2; exit}' \"$d/tzdata.zi\" 2>/dev/null)\"; " +
    "  [ -n \"$l\" ] && [ \"$l\" != \"$tz\" ] || break; tz=\"$l\"; " +
    "done"

// ±DDMM[SS]±DDDMM[SS], as zone1970.tab writes it
function parseCoord(s) {
    var m = /^([+-]\d{2})(\d{2})(\d{2})?([+-]\d{3})(\d{2})(\d{2})?$/.exec(String(s || "").trim())
    if (!m) return null
    var latDeg = Math.abs(Number(m[1])), latMin = Number(m[2]), latSec = m[3] ? Number(m[3]) : 0
    var lonDeg = Math.abs(Number(m[4])), lonMin = Number(m[5]), lonSec = m[6] ? Number(m[6]) : 0
    if (latMin >= 60 || lonMin >= 60 || latSec >= 60 || lonSec >= 60
            || latDeg > 90 || lonDeg > 180
            || (latDeg === 90 && (latMin > 0 || latSec > 0))
            || (lonDeg === 180 && (lonMin > 0 || lonSec > 0))) return null
    var latSign = m[1].charAt(0) === "-" ? -1 : 1
    var lonSign = m[4].charAt(0) === "-" ? -1 : 1
    return {
        lat: latSign * (latDeg + latMin / 60 + latSec / 3600),
        lon: lonSign * (lonDeg + lonMin / 60 + lonSec / 3600)
    }
}

// the last part of a zone reads as its place: America/Argentina/Buenos_Aires is Buenos Aires
function placeName(zone) {
    var parts = String(zone || "").trim().split("/")
    return parts[parts.length - 1].replace(/_/g, " ")
}

// a city picked in Settings, "Hamburg, Germany|DE|53.55|9.99": its label, country and coordinates
var chosenPattern = /^$|^[^\u0000-\u001F\u007F|]{1,80}\|[A-Z]{0,2}\|-?\d{1,2}\.\d{2}\|-?\d{1,3}\.\d{2}$/
function chosen(text) {
    var value = String(text || "")
    if (value.length === 0 || !chosenPattern.test(value)) return null
    var fields = value.split("|")
    var lat = Number(fields[2]), lon = Number(fields[3])
    if (Math.abs(lat) > 90 || Math.abs(lon) > 180) return null
    return { label: fields[0], name: fields[0].split(",")[0], country: fields[1], lat: lat, lon: lon, zone: value }
}

// split one line of the script's output
function parseLine(text) {
    var fields = String(text || "").trim().split("\t")
    var coord = parseCoord(fields[0])
    if (!coord) return null
    coord.zone = fields.length > 1 ? fields[1] : ""
    // zone1970.tab lists every country sharing a zone, the one holding its city first
    coord.country = fields.length > 2 ? fields[2].split(",")[0].trim().toUpperCase() : ""
    return coord
}

// the countries whose weather reports read in Fahrenheit, US territories included
function usesFahrenheit(country) {
    return ["US", "PR", "GU", "VI", "AS", "MP", "UM", "LR", "BS", "BZ", "KY", "PW", "FM", "MH"]
        .indexOf(String(country || "")) >= 0
}
