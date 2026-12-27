import QtQuick
import "NoticePrivacy.js" as NoticePrivacy

// Adapter over existing desktop notice feeds. No mailbox polling or account credentials.
QtObject {
    id: state
    property var feed: null
    property bool blocked: false
    property double clearedAt: 0
    property var dismissed: []
    // A delegate from before a privacy transition is never an action token
    // again. Dismissed receipts remain session-local across the transition.
    property int viewGeneration: 0
    onBlockedChanged: ++viewGeneration
    readonly property var rows: {
        if (blocked) return []
        const result = []
        const seen = new Set()
        for (const notice of (feed?.history ?? [])) {
            const group = sourceGroup(notice.source)
            if (!group || notice.id === undefined || !(Number(notice.at) > clearedAt)) continue
            const receiptKey = NoticePrivacy.receiptKey(notice)
            if (!receiptKey || dismissed.includes(receiptKey) || seen.has(receiptKey)) continue
            seen.add(receiptKey)
            result.push({key: JSON.stringify([viewGeneration, receiptKey]), receiptKey: receiptKey,
                         id: notice.id, receipt: notice.receipt ?? "", group: group, source: String(notice.source),
                         summary: String(notice.summary ?? "").slice(0, 512),
                         at: Number(notice.at), actionable: notice.actionable === true && notice.current !== false})
        }
        return result.sort((a, b) => b.at - a.at)
    }

    function sourceGroup(source) { return NoticePrivacy.sourceGroup(source) }
    function dismiss(key) {
        if (blocked) return false
        const row = rows.find(item => item.key === key)
        if (!row) return false
        dismissed = dismissed.concat([row.receiptKey]).slice(-2000)
        return true
    }
    function clear() {
        if (!blocked) dismissed = [...new Set(dismissed.concat(rows.map(row => row.receiptKey)))].slice(-2000)
    }
    function open(key) {
        if (blocked || !feed) return false
        const row = rows.find(item => item.key === key)
        const current = row?.actionable ? NoticePrivacy.currentReceipt(feed.history, row) : null
        return NoticePrivacy.openReceipt(feed, current)
    }
}
