.pragma library

// sway gives no coordinates and lists workspaces as they were made; it shows them by leading number, then the rest
function place(name, index) {
    const number = parseInt(name, 10)
    return /^[0-9]/.test(name) ? number : 1e9 + index
}

// the number a workspace goes by, as Sway's "workspace number 10" finds "10: web"
function label(name) {
    return /^[0-9]{1,3}(?![0-9])/.exec(name)?.[0] ?? ""
}

// rows: { ref, name, order, active, urgent, outputs }, one per workspace the compositor shows. The bar numbers each
// output's workspaces 1, 2, 3 in the compositor's order, as on niri; one no output claims shows on every bar. A slot
// is a place, so a workspace named with a number shows that instead: Sway's 1 and 3, with 2 gone, fill slots 1 and 2
function numbered(rows, allOutputs) {
    const sorted = rows.slice().sort((a, b) => a.order - b.order || a.ref - b.ref)
    const counts = Object.create(null)
    const out = []
    for (const row of sorted) {
        for (const output of row.outputs.length > 0 ? row.outputs : allOutputs) {
            counts[output] = (counts[output] ?? 0) + 1
            out.push({ wsId: counts[output], name: row.name, output: output, active: row.active,
                urgent: row.urgent, occupied: false, ref: row.ref, label: label(row.name) })
        }
    }
    return out
}
