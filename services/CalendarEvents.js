.pragma library

// khal prints 21 December 2013 in the same format it expects on the command line
function datePattern(text) {
    const line = /^longdateformat:[ \t]*(.+)$/m.exec(text)
    if (!line) return null
    const parts = line[1].trim().split(/(\d+)/)
    const year = parts.findIndex(part => part === "2013" || part === "13")
    const month = parts.indexOf("12")
    const day = parts.indexOf("21")
    if (parts.length !== 7 || year < 0 || month < 0 || day < 0) return null
    return { parts, year, month, day }
}

function formatDate(pattern, year, month, day) {
    const parts = pattern.parts.slice()
    parts[pattern.year] = String(year).padStart(4, "0").slice(-parts[pattern.year].length)
    parts[pattern.month] = String(month).padStart(2, "0")
    parts[pattern.day] = String(day).padStart(2, "0")
    return parts.join("")
}

function dayKey(heading, pattern) {
    const parts = heading.trim().split(/(\d+)/)
    if (parts.length !== 7 || parts[pattern.year].length !== pattern.parts[pattern.year].length) return ""
    for (let i = 0; i < parts.length; i += 2)
        if (parts[i] !== pattern.parts[i]) return ""
    let year = Number(parts[pattern.year])
    if (parts[pattern.year].length === 2) year += year < 69 ? 2000 : 1900
    const month = Number(parts[pattern.month])
    const day = Number(parts[pattern.day])
    const date = new Date(year, month - 1, day)
    if (date.getFullYear() !== year || date.getMonth() + 1 !== month || date.getDate() !== day) return ""
    return String(year).padStart(4, "0") + "-" + String(month).padStart(2, "0") + "-" + String(day).padStart(2, "0")
}

function parseList(text, pattern) {
    const days = {}
    if (!pattern) return days
    let key = ""
    for (const line of text.split(/\r?\n/)) {
        if (line.startsWith("\x1e")) {
            key = dayKey(line.slice(1), pattern)
            continue
        }
        if (!key || line.startsWith("critical:")) continue
        const fields = line.split("\x1f")
        if (fields.length !== 3 || (fields[2] !== "True" && fields[2] !== "False")) continue
        const allDay = fields[2] === "True"
        const time = allDay ? "All day" : fields[0].replace(/(\d{1,2}:\d{2}):00\b/g, "$1")
        if (!days[key]) days[key] = []
        days[key].push({ time, title: fields[1], allDay, end: allDay ? -1 : endMinute(time) })
    }
    return days
}

// the minute of the day it ends, -1 for one that runs past midnight
function endMinute(time) {
    const at = (time.match(/\d{1,2}:\d{2}(\s*[ap]m)?/gi) || []).map(text => {
        const hour = parseInt(text)
        return (/[ap]m$/i.test(text) ? hour % 12 + (/pm$/i.test(text) ? 12 : 0) : hour) * 60 + Number(text.split(":")[1].slice(0, 2))
    })
    if (at.length === 0 || /→\s*$/.test(time) || (at.length > 1 && at[1] <= at[0])) return -1
    return at[at.length - 1]
}

// a month read again in place of what was known of it. The days outside it stay: stepping one month on took today's
// events off the card, which shrank under the arrow
function merged(known, first, last, days) {
    const out = Object.assign({}, days)
    for (const key in known) if (key < first || key > last) out[key] = known[key]
    return out
}

// three of a day's events, from the first not over by that minute; the last three once all are
function nextThree(events, minute) {
    const open = events.findIndex(event => event.end < 0 || event.end > minute)
    const from = Math.min(open < 0 ? events.length : open, events.length - 3)
    return events.slice(from, from + 3)
}

// the first day after this one with something on it, "" for none known
function dayAfter(days, key) {
    return Object.keys(days).filter(other => other > key).sort()[0] ?? ""
}
