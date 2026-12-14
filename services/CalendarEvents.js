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
        days[key].push({ time, title: fields[1], allDay })
    }
    return days
}
