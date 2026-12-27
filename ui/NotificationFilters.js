.pragma library

function fold(text) {
    return String(text ?? "").toLocaleLowerCase().replace(/ı/g,"i").normalize("NFD").replace(/[\u0300-\u036f]/g,"")
}
function matching(rows, query, category, seenBefore) {
    const terms = fold(query).trim().split(/\s+/).filter(Boolean).slice(0,12)
    return Array.from(rows ?? []).filter(row => {
        if (category === "desktop" && !row.desktop || category === "ai" && row.desktop
            || category === "approval" && (row.desktop || row.approval !== true)
            || category === "unread" && !(seenBefore >= 0 && row.at > seenBefore)) return false
        // Only fields already presented in the notification surface. Do not
        // inspect raw project paths, file contents, or provider logs.
        const fields = row.desktop ? [row.source,row.summary,row.body] : [row.source,row.project,row.model,(row.session ?? "").slice(-8)]
        const indexed = fold(fields.join(" "))
        return terms.every(term => indexed.includes(term))
    })
}
