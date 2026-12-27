import QtQuick
import "NoticePrivacy.js" as NoticePrivacy

// Adapter over existing desktop notice feeds. No mailbox polling or account credentials.
QtObject {
    id: state
    property var feed: null
    property bool blocked: false
    property double clearedAt: 0
    property var dismissed: []
    readonly property var rows: {
        if (blocked) return []
        const result = []
        const seen = new Set()
        for (const notice of (feed?.history ?? [])) {
            const group = sourceGroup(notice.source)
            if (!group || notice.id === undefined || !(Number(notice.at) > clearedAt)) continue
            const key = entryKey(notice, group)
            if (dismissed.includes(key) || seen.has(key)) continue
            seen.add(key)
            result.push({key: key, id: notice.id, group: group, source: String(notice.source),
                         summary: String(notice.summary ?? "").slice(0, 512),
                         at: Number(notice.at), actionable: notice.actionable === true && notice.current !== false})
        }
        return result.sort((a, b) => b.at - a.at)
    }

    function sourceGroup(source) { return NoticePrivacy.sourceGroup(source) }
    function entryKey(notice, group) { return JSON.stringify([String(notice.id), Number(notice.at), group]) }
    function dismiss(key) {
        if (blocked || !rows.some(row => row.key === key)) return false
        dismissed = dismissed.concat([key]).slice(-2000)
        return true
    }
    function clear() {
        if (!blocked) dismissed = [...new Set(dismissed.concat(rows.map(row => row.key)))].slice(-2000)
    }
    function open(key) {
        if (blocked || !feed) return false
        const row = rows.find(item => item.key === key)
        return !!row?.actionable && feed.open(row.id) === true
    }
}
