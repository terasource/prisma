#include "token_counts.h"

#include <QJsonArray>
#include <QJsonDocument>

#include <limits>

namespace {
constexpr qint64 maxLogRecordBytes = 1024 * 1024;

// Consume a whole physical line, even if it exceeds our JSON budget. A partial
// tail is not a new JSONL record and must never be parsed as one.
QByteArray nextLogRecord(QIODevice &file, bool &oversized)
{
    auto line = file.readLine(maxLogRecordBytes + 2);
    oversized = line.size() > maxLogRecordBytes;
    if (!oversized)
        return line;
    while (!line.endsWith('\n') && !file.atEnd()) {
        line = file.readLine(maxLogRecordBytes + 2);
        if (line.isEmpty())
            break;
    }
    return {};
}

qint64 sum(qint64 first, qint64 second)
{
    return first + qMin(second, std::numeric_limits<qint64>::max() - first);
}

qint64 count(const QJsonObject &object, const char *key)
{
    return qMax(qint64(0), object.value(QLatin1String(key)).toInteger());
}

bool withinDay(const QJsonObject &event, const QDateTime &start)
{
    const auto timestamp = QDateTime::fromString(event.value("timestamp").toString(), Qt::ISODate);
    return timestamp.isValid() && timestamp >= start && timestamp < start.addDays(1);
}

qint64 cachedCreation(const QJsonObject &usage)
{
    if (usage.value("cache_creation_input_tokens").isDouble())
        return count(usage, "cache_creation_input_tokens");
    const auto details = usage.value("cache_creation").toObject();
    return sum(count(details, "ephemeral_5m_input_tokens"), count(details, "ephemeral_1h_input_tokens"));
}

TokenCounts claudeCounts(const QJsonObject &usage, const char *uncached)
{
    return {sum(sum(count(usage, uncached), count(usage, "cache_read_input_tokens")), cachedCreation(usage)),
            count(usage, "output_tokens")};
}
}

void TokenCounts::add(const TokenCounts &other)
{
    input = sum(input, other.input);
    output = sum(output, other.output);
}

CodexUsage readCodexUsage(QIODevice &file, const QDateTime &start)
{
    CodexUsage result;
    TokenCounts previous;
    bool hasMetadata = false;
    bool hasBaseline = true;
    while (!file.atEnd()) {
        bool oversized = false;
        const auto line = nextLogRecord(file, oversized);
        if (oversized)
            hasBaseline = false;
        if (!line.contains("\"token_count\"") && !line.contains("\"session_meta\""))
            continue;

        const auto event = QJsonDocument::fromJson(line).object();
        const auto payload = event.value("payload").toObject();
        if (!hasMetadata && event.value("type").toString() == u"session_meta") {
            hasMetadata = true;
            result.sessionId = payload.value("id").toString();
            result.provider = payload.value("model_provider").toString();
            result.cwd = payload.value("cwd").toString();
            continue;
        }
        if (event.value("type").toString() != u"event_msg" || payload.value("type").toString() != u"token_count")
            continue;

        const auto info = payload.value("info").toObject();
        const auto total = info.value("total_token_usage").toObject();
        if (!total.contains("input_tokens") || !total.contains("output_tokens"))
            continue;
        const TokenCounts current{count(total, "input_tokens"), count(total, "output_tokens")};
        if (hasBaseline && withinDay(event, start)) {
            if (current.input >= previous.input && current.output >= previous.output) {
                result.counts.add({current.input - previous.input, current.output - previous.output});
            } else {
                const auto last = info.value("last_token_usage").toObject();
                result.counts.add(last.isEmpty() ? current
                    : TokenCounts{count(last, "input_tokens"), count(last, "output_tokens")});
            }
        }
        previous = current;
        hasBaseline = true;
    }
    return result;
}

static void attributeMessage(QHash<QString, QString> *values, const QString &id, const QString &value)
{
    if (!values || value.isEmpty())
        return;
    auto it = values->find(id);
    if (it == values->end())
        values->insert(id, value);
    else if (it.value() != value)
        it.value().clear(); // Ambiguous metadata: do not guess.
}

QHash<QString, TokenCounts> readClaudeUsage(QIODevice &file, const QDateTime &start,
                                            QHash<QString, QString> *workingDirectories, QHash<QString, QString> *sessionIds)
{
    QHash<QString, TokenCounts> messages;
    while (!file.atEnd()) {
        bool oversized = false;
        const auto line = nextLogRecord(file, oversized);
        if (!line.contains("\"usage\""))
            continue;

        const auto event = QJsonDocument::fromJson(line).object();
        if (event.value("type").toString() != u"assistant" || !withinDay(event, start))
            continue;
        const auto message = event.value("message").toObject();
        const auto id = message.value("id").toString();
        const auto usage = message.value("usage").toObject();
        if (id.isEmpty() || usage.isEmpty() || message.value("model").toString() == u"<synthetic>")
            continue;
        const auto tokens = claudeCounts(usage, "input_tokens");
        attributeMessage(workingDirectories, id, event.value("cwd").toString());
        attributeMessage(sessionIds, id, event.value("sessionId").toString());
        auto &current = messages[id];
        current.input = qMax(current.input, tokens.input);
        current.output = qMax(current.output, tokens.output);
    }
    return messages;
}

namespace {
// False when the file is as it was. A new day or a rewritten file starts over.
bool logChanged(QFile &file, const QDateTime &start, LoggedUsage &known)
{
    const auto modified = file.fileTime(QFileDevice::FileModificationTime);
    const auto size = file.size();
    if (known.start != start || size < known.size)
        known = {};
    else if (known.size == size && known.modified == modified)
        return false;
    known.start = start;
    known.modified = modified;
    known.size = size;
    return true;
}

// Where the last complete line ends; a line still being written is read again next time.
qint64 completeEnd(QFile &file, qint64 from, qint64 to)
{
    constexpr qint64 block = 65536;
    while (to > from) {
        const auto begin = qMax(from, to - block);
        file.seek(begin);
        const auto index = file.read(to - begin).lastIndexOf('\n');
        if (index >= 0)
            return begin + index + 1;
        to = begin;
    }
    return from;
}
}

void followClaudeLog(QFile &file, const QDateTime &start, LoggedUsage &known)
{
    if (!logChanged(file, start, known))
        return;
    const auto end = completeEnd(file, known.offset, known.size);
    file.seek(known.offset);
    const auto added = readClaudeUsage(file, start, &known.directories, &known.sessions);
    known.offset = end;
    for (auto it = added.cbegin(); it != added.cend(); ++it) {
        auto &counts = known.messages[it.key()];
        counts.input = qMax(counts.input, it.value().input);
        counts.output = qMax(counts.output, it.value().output);
    }
}

void followCodexLog(QFile &file, const QDateTime &start, LoggedUsage &known)
{
    if (logChanged(file, start, known))
        known.codex = readCodexUsage(file, start);
}

UsagePage parseUsagePage(UsageProvider provider, const QJsonObject &report)
{
    UsagePage page;
    if (!report.value("data").isArray())
        return page;
    if (report.value("has_more").toBool()) {
        page.next = report.value("next_page").toString();
        if (page.next.isEmpty())
            return page;
    }

    for (const auto &bucket : report.value("data").toArray()) {
        const auto results = bucket.toObject().value("results");
        if (!results.isArray())
            return {};
        for (const auto &value : results.toArray()) {
            const auto result = value.toObject();
            const auto input = provider == UsageProvider::OpenAI ? "input_tokens" : "uncached_input_tokens";
            if (!result.value(QLatin1String(input)).isDouble() || !result.value("output_tokens").isDouble())
                return {};
            page.counts.add(provider == UsageProvider::OpenAI
                ? TokenCounts{count(result, "input_tokens"), count(result, "output_tokens")}
                : claudeCounts(result, "uncached_input_tokens"));
        }
    }
    page.valid = true;
    return page;
}
