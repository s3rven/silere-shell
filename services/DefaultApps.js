.pragma library

// one row per kind of file or link: the type that stands for it, and every type a pick covers when the app opens it
var kinds = [
    { id: "browser",  glyph: "󰖟", label: "Web browser", probe: "x-scheme-handler/https",
      covers: /^(text\/html|application\/xhtml\+xml|x-scheme-handler\/(https?|about|unknown))$/ },
    { id: "mail",     glyph: "󰇮", label: "Email",       probe: "x-scheme-handler/mailto",
      covers: /^x-scheme-handler\/mailto$/ },
    { id: "files",    glyph: "󰉋", label: "Folders",     probe: "inode/directory",
      covers: /^inode\/directory$/ },
    { id: "images",   glyph: "󰋩", label: "Images",      probe: "image/png",
      covers: /^image\// },
    { id: "video",    glyph: "󰕧", label: "Video",       probe: "video/mp4",
      covers: /^video\// },
    { id: "music",    glyph: "󰝚", label: "Music",       probe: "audio/mpeg",
      covers: /^audio\// },
    { id: "pdf",      glyph: "󰈦", label: "PDF",         probe: "application/pdf",
      covers: /^application\/pdf$/ },
    { id: "text",     glyph: "󰈙", label: "Text",        probe: "text/plain",
      covers: /^text\/(?!html$|calendar$|x?-?vcard$)/ },
    { id: "archives", glyph: "󰗄", label: "Archives",    probe: "application/zip",
      covers: /^application\/(zip|gzip|zstd|vnd\.rar|x-(rar|tar|cpio|7z-compressed|xz|bzip2?|lzma|lz4|zstd|gzip)|x-[a-z0-9-]*compressed-tar)$/ }
]

function kind(id) {
    return kinds.filter(function (k) { return k.id === id })[0] || null
}

// "type=a.desktop;b.desktop;" lines from the installed apps' caches, and "@type a.desktop" for what opens each kind now
function parse(text) {
    var apps = Object.create(null), current = Object.create(null)
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i]
        if (line[0] === "@") {
            var gap = line.indexOf(" ")
            if (gap > 1) current[line.slice(1, gap)] = line.slice(gap + 1).trim()
            continue
        }
        var eq = line.indexOf("=")
        if (eq < 1) continue
        var type = line.slice(0, eq)
        var ids = line.slice(eq + 1).split(";")
        for (var j = 0; j < ids.length; j++) {
            var id = ids[j].trim()
            // the id goes to xdg-mime as an argument
            if (!/^[^\s\/-][^\s\/]*\.desktop$/.test(id)) continue
            if (!apps[type]) apps[type] = []
            if (apps[type].indexOf(id) < 0) apps[type].push(id)
        }
    }
    return { apps: apps, current: current }
}

function typesFor(kind, app, apps) {
    return Object.keys(apps).filter(function (type) {
        return kind.covers.test(type) && apps[type].indexOf(app) >= 0
    })
}
