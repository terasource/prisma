#include "token_counts.h"

#include <QBuffer>
#include <QDateTime>
#include <QJsonDocument>
#include <QTemporaryFile>

#include <cstdio>

namespace {
bool expect(const TokenCounts &counts, qint64 input, qint64 output, const char *label)
{
    if (counts.input == input && counts.output == output)
        return true;
    std::fprintf(stderr, "%s: got %lld input and %lld output\n", label,
                 static_cast<long long>(counts.input), static_cast<long long>(counts.output));
    return false;
}

QJsonObject object(const QByteArray &json)
{
    return QJsonDocument::fromJson(json).object();
}
}

int main()
{
    const auto midnight = QDateTime::fromString(QStringLiteral("2026-12-11T00:00:00+03:00"), Qt::ISODate);
    QByteArray codex = R"JSON(
{"timestamp":"2026-12-10T20:47:00Z","type":"session_meta","payload":{"model_provider":"openai","cwd":"/home/test/project"}}
{"timestamp":"2026-12-10T20:51:00Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":70,"output_tokens":8}}}}
{"timestamp":"2026-12-10T21:02:00Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":200,"output_tokens":30}}}}
{"timestamp":"2026-12-10T21:03:00Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":200,"output_tokens":30}}}}
{"timestamp":"2026-12-10T21:04:00Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":240,"output_tokens":50}}}}
)JSON";
    QBuffer codexFile(&codex);
    codexFile.open(QIODevice::ReadOnly);
    const auto session = readCodexUsage(codexFile, midnight);
    if (session.provider != QStringLiteral("openai") || session.cwd != QStringLiteral("/home/test/project") || !expect(session.counts, 170, 42, "Codex cumulative counts"))
        return 1;

    QByteArray claude = R"JSON(
{"type":"assistant","timestamp":"2026-12-10T21:01:00Z","cwd":"/home/test/project","sessionId":"example","message":{"id":"msg_1","usage":{"input_tokens":10,"cache_read_input_tokens":20,"cache_creation_input_tokens":8,"output_tokens":1}}}
{"type":"assistant","timestamp":"2026-12-10T21:01:01Z","cwd":"/home/test/project","sessionId":"example","message":{"id":"msg_1","usage":{"input_tokens":10,"cache_read_input_tokens":20,"cache_creation_input_tokens":8,"output_tokens":6}}}
{"type":"assistant","timestamp":"2026-12-10T21:02:00Z","message":{"id":"msg_2","usage":{"input_tokens":4,"cache_creation":{"ephemeral_1h_input_tokens":6},"output_tokens":2}}}
{"type":"assistant","timestamp":"2026-12-10T21:03:00Z","cwd":"/home/test/a","message":{"id":"conflict","usage":{"input_tokens":1,"output_tokens":1}}}
{"type":"assistant","timestamp":"2026-12-10T21:04:00Z","cwd":"/home/test/b","message":{"id":"conflict","usage":{"input_tokens":1,"output_tokens":1}}}
{"type":"assistant","timestamp":"2026-12-10T21:05:00Z","cwd":"/home/test/a","message":{"id":"conflict","usage":{"input_tokens":1,"output_tokens":1}}}
{"type":"assistant","timestamp":"2026-12-10T20:10:00Z","message":{"id":"yesterday","usage":{"input_tokens":100,"output_tokens":10}}}
)JSON";
    QBuffer claudeFile(&claude);
    claudeFile.open(QIODevice::ReadOnly);
    QHash<QString, QString> paths;
    QHash<QString, QString> sessions;
    const auto messages = readClaudeUsage(claudeFile, midnight, &paths, &sessions);
    if (sessions.value("msg_1") != QStringLiteral("example") || sessions.contains("msg_2"))
        return 1;
    if (paths.value("msg_1") != QStringLiteral("/home/test/project") || paths.contains("msg_2")
        || !paths.contains("conflict") || !paths.value("conflict").isEmpty())
        return 1;
    if (messages.size() != 3 || !expect(messages.value("msg_1"), 38, 6, "Claude request de-duplication")
        || !expect(messages.value("msg_2"), 10, 2, "Claude cached input"))
        return 1;

    // An oversized physical line can contain a syntactically valid JSON tail.
    // Neither provider may treat that tail as an independent record.
    const QByteArray oversize(2 * 1024 * 1024, 'x');
    QByteArray corruptClaude = oversize + claude.mid(1, claude.indexOf('\n', 1) - 1) + '\n'
        + R"JSON({"type":"assistant","timestamp":"2026-12-10T21:06:00Z","message":{"id":"valid","usage":{"input_tokens":5,"output_tokens":2}}})JSON";
    QBuffer corruptClaudeFile(&corruptClaude);
    corruptClaudeFile.open(QIODevice::ReadOnly);
    const auto afterCorruption = readClaudeUsage(corruptClaudeFile, midnight);
    if (afterCorruption.size() != 1 || !expect(afterCorruption.value("valid"), 5, 2, "Oversized Claude recovery"))
        return 1;

    // If a cumulative sample was skipped, the next sample is a new baseline.
    const auto mid = codex.indexOf("{\"timestamp\":\"2026-12-10T21:02");
    QByteArray corruptCodex = codex.left(mid) + oversize + '\n' + codex.mid(mid);
    QBuffer corruptCodexFile(&corruptCodex);
    corruptCodexFile.open(QIODevice::ReadOnly);
    if (!expect(readCodexUsage(corruptCodexFile, midnight).counts, 40, 20, "Oversized Codex baseline reset"))
        return 1;

    // A growing log is followed from where it was left, also when a line was only half written.
    {
        const auto line = [](const char *id, int input) {
            return QByteArray(R"JSON({"type":"assistant","timestamp":"2026-12-10T21:06:00Z","cwd":"/p","message":{"id":")JSON") + id
                + R"JSON(","usage":{"input_tokens":)JSON" + QByteArray::number(input) + R"JSON(,"output_tokens":1}}})JSON" + '\n';
        };
        QTemporaryFile log;
        LoggedUsage known;
        const auto append = [&](const QByteArray &text) {
            log.seek(log.size());
            log.write(text);
            log.flush();
            QFile file(log.fileName());
            file.open(QIODevice::ReadOnly);
            followClaudeLog(file, midnight, known);
        };
        if (!log.open())
            return 1;
        const auto second = line("b", 7);
        append(line("a", 5) + second.left(40));
        if (known.messages.size() != 1 || known.offset != line("a", 5).size())
            return 1;
        append(second.mid(40));
        append(line("a", 9));
        if (known.messages.size() != 2 || !expect(known.messages.value("a"), 9, 1, "Followed log")
            || !expect(known.messages.value("b"), 7, 1, "Completed line") || known.directories.value("b") != u"/p")
            return 1;
        log.resize(0);
        append(line("c", 2));
        if (known.messages.size() != 1 || !known.messages.contains("c"))
            return 1;
    }

    const auto openai = parseUsagePage(UsageProvider::OpenAI, object(R"JSON({
"data":[{"results":[{"input_tokens":100,"input_cached_tokens":40,"output_tokens":22}]}],
"has_more":true,"next_page":"cursor"} )JSON"));
    const auto anthropic = parseUsagePage(UsageProvider::Anthropic, object(R"JSON({
"data":[{"results":[{"uncached_input_tokens":18,"cache_read_input_tokens":7,
"cache_creation":{"ephemeral_5m_input_tokens":5,"ephemeral_1h_input_tokens":9},"output_tokens":12}]}],
"has_more":false,"next_page":null})JSON"));
    return openai.valid && openai.next == QStringLiteral("cursor") && expect(openai.counts, 100, 22, "OpenAI API")
        && anthropic.valid && expect(anthropic.counts, 39, 12, "Anthropic API")
        && !parseUsagePage(UsageProvider::Anthropic, {}).valid ? 0 : 1;
}
