#include "prompt_activity.h"
#include "gemini_sessions.h"

#include <QFile>
#include <QDir>
#include <QJsonDocument>
#include <QTemporaryDir>

#include <cstdio>

namespace {
void codex(PromptState &state, const QByteArray &line)
{
    readPromptEvent(state, UsageProvider::OpenAI, QJsonDocument::fromJson(line).object());
}
void claude(PromptState &state, const QByteArray &line)
{
    readPromptEvent(state, UsageProvider::Anthropic, QJsonDocument::fromJson(line).object());
}
bool expect(PromptPhase expected, const PromptState &state, const char *label)
{
    if (expected == state.phase)
        return true;
    std::fprintf(stderr, "%s: got phase %d, expected %d\n", label, int(state.phase), int(expected));
    return false;
}

bool append(const QString &path, const QByteArray &data)
{
    QFile file(path);
    return file.open(QIODevice::WriteOnly | QIODevice::Append) && file.write(data) == data.size();
}

bool scanNewLogEntries()
{
    const QTemporaryDir logs;
    const auto path = logs.filePath(QStringLiteral("rollout.jsonl"));
    const auto now = QDateTime::currentDateTimeUtc();
    const auto event = [&now](const char *kind) {
        return QJsonDocument(QJsonObject{{"timestamp", now.toString(Qt::ISODate)},
            {"type", "event_msg"}, {"payload", QJsonObject{{"type", QString::fromLatin1(kind)}, {"turn_id", "scan"}}}})
            .toJson(QJsonDocument::Compact);
    };
    if (!logs.isValid() || !append(path, R"JSON({"type":"session_meta","payload":{"id":"42eafdda-faed-4b41-8dfc-bbcecbcf420d","cwd":"/tmp/example"}})JSON" "\n"
                                  + event("task_started") + '\n'))
        return false;
    const auto started = scanPrompts(logs.path(), {}, now, {});
    if (started.activities.size() != 1 || !started.activities.first().toMap().value("active").toBool())
        return false;
    if (!append(path, event("task_complete")))
        return false;
    const auto partial = scanPrompts(logs.path(), {}, now, started.files);
    if (partial.activities != started.activities || !append(path, "\n"))
        return false;
    const auto finished = scanPrompts(logs.path(), {}, now, partial.files);
    const auto activity = finished.activities.value(0).toMap();
    return finished.activities.size() == 1
        && activity.value("phase").toString() == u"finished"
        && activity.value("session").toString() == u"42eafdda-faed-4b41-8dfc-bbcecbcf420d"
        && activity.value("cwd").toString() == u"/tmp/example";
}

bool scanGeminiRecords()
{
    const QTemporaryDir home;
    if (!QDir(home.path()).mkpath("tmp/project/chats"))
        return false;
    const auto path = home.filePath("tmp/project/chats/session-test.jsonl");
    if (!append(home.filePath("projects.json"), R"JSON({"projects":{"/tmp/fixture":"project"}})JSON"))
        return false;
    const auto now = QDateTime::currentDateTimeUtc();
    const auto line = [&now](QJsonObject msg, int seconds) {
        msg.insert("timestamp", now.addSecs(seconds).toString(Qt::ISODateWithMs));
        return QJsonDocument(msg).toJson(QJsonDocument::Compact) + '\n';
    };
    if (!append(path, R"JSON({"sessionId":"test","kind":"main"})JSON" "\n"
        + line({{"id","one"},{"type","user"},{"content","test"}}, -10)
        + line({{"id","two"},{"type","gemini"},{"model","gemini-test"}}, -8)))
        return false;
    const auto active = scanPrompts({}, {}, now, {}, home.path());
    const auto current = active.activities.value(0).toMap();
    if (current.value("source").toString() != u"Gemini CLI" || current.value("phase").toString() != u"tools"
        || current.value("project").toString() != u"fixture" || current.value("model").toString() != u"gemini-test")
        return false;
    const auto answer = line({{"id","three"},{"type","gemini"},{"model","gemini-test"},{"content","done"},
        {"tokens",QJsonObject{{"input",140},{"output",21},{"cached",120},{"thoughts",7}}}}, -4);
    if (!append(path, answer + answer))
        return false;
    const auto finished = scanPrompts({}, {}, now, active.files, home.path()).activities.value(0).toMap();
    if (finished.value("phase").toString() != u"finished" || finished.value("session").toString() != u"test")
        return false;
    const auto counts = readGeminiUsage(home.path(), now.addSecs(-60));
    if (counts.input != 140 || counts.output != 28
        || !append(path, R"JSON({"$rewindTo":"three"})JSON" "\n"))
        return false;
    const auto rewound = scanPrompts({}, {}, now, {}, home.path()).activities.value(0).toMap();
    return rewound.value("phase").toString() == u"tools";
}
}

int main()
{
    PromptState codexState;
    codex(codexState, R"JSON({"timestamp":"2026-12-11T12:00:00Z","type":"event_msg","payload":{"type":"task_started","turn_id":"main"}})JSON");
    if (!expect(PromptPhase::Working, codexState, "Codex start") || !codexState.started.isValid())
        return 1;
    codex(codexState, R"JSON({"timestamp":"2026-12-11T12:00:01Z","type":"response_item","payload":{"type":"function_call","call_id":"first"}})JSON");
    codex(codexState, R"JSON({"timestamp":"2026-12-11T12:00:02Z","type":"response_item","payload":{"type":"custom_tool_call","call_id":"second"}})JSON");
    codex(codexState, R"JSON({"timestamp":"2026-12-11T12:00:03Z","type":"response_item","payload":{"type":"function_call_output","call_id":"first"}})JSON");
    codex(codexState, R"JSON({"timestamp":"2026-12-11T12:00:04Z","type":"event_msg","payload":{"type":"task_complete","turn_id":"child","root_turn_id":"main"}})JSON");
    if (!expect(PromptPhase::Tools, codexState, "The second tool is still running") || codexState.completedTools != 1)
        return 1;
    codex(codexState, R"JSON({"timestamp":"2026-12-11T12:00:04Z","type":"event_msg","payload":{"type":"plan_update","plan":[{"status":"completed"},{"status":"in_progress"},{"status":"pending"}]}})JSON");
    if (codexState.planDone != 1 || codexState.planTotal != 3)
        return 1;
    codex(codexState, R"JSON({"timestamp":"2026-12-11T12:00:05Z","type":"event_msg","payload":{"type":"turn_aborted","turn_id":"main"}})JSON");
    if (!expect(PromptPhase::Stopped, codexState, "Codex cancellation"))
        return 1;

    PromptState claudeState;
    claude(claudeState, R"JSON({"timestamp":"2026-12-11T12:00:00Z","type":"user","message":{"content":[{"type":"text","text":"Synthetic test"}]}})JSON");
    claude(claudeState, R"JSON({"timestamp":"2026-12-11T12:00:01Z","type":"assistant","message":{"stop_reason":"tool_use","content":[{"type":"tool_use","id":"tool_1"}]}})JSON");
    if (!expect(PromptPhase::Tools, claudeState, "Claude tool"))
        return 1;
    claude(claudeState, R"JSON({"timestamp":"2026-12-11T12:00:02Z","type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"tool_1"}]}})JSON");
    if (!expect(PromptPhase::Working, claudeState, "Claude resumes after tool") || claudeState.completedTools != 1)
        return 1;
    claude(claudeState, R"JSON({"timestamp":"2026-12-11T12:00:03Z","type":"assistant","message":{"stop_reason":"end_turn","content":[{"type":"text","text":"Done"}]}})JSON");
    if (!scanGeminiRecords()) {
        std::fprintf(stderr, "Gemini session, activity or token totals were incorrect\n");
        return 1;
    }
    return expect(PromptPhase::Finished, claudeState, "Claude end of turn") && scanNewLogEntries() ? 0 : 1;
}
