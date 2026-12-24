#include "prompt_activity.h"
#include "gemini_sessions.h"

#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>

#include <algorithm>

namespace {
bool running(PromptPhase phase)
{
    return phase == PromptPhase::Working || phase == PromptPhase::Tools || phase == PromptPhase::Writing
        || phase == PromptPhase::Approval;
}

void begin(PromptState &state, const QDateTime &at, const QString &id = {})
{
    state.phase = PromptPhase::Working;
    state.started = at;
    state.updated = at;
    state.turn = id;
    state.tools.clear();
    state.completedTools = 0;
    state.planDone = 0;
    state.planTotal = 0;
}

void transition(PromptState &state, PromptPhase phase, const QDateTime &at)
{
    state.phase = phase;
    state.updated = qMax(state.updated, at);
}

void startTool(PromptState &state, const QString &id, const QDateTime &at)
{
    if (!id.isEmpty())
        state.tools.insert(id);
    transition(state, PromptPhase::Tools, at);
}

void finishTool(PromptState &state, const QString &id, const QDateTime &at)
{
    if (state.tools.remove(id))
        ++state.completedTools;
    transition(state, state.tools.isEmpty() ? PromptPhase::Working : PromptPhase::Tools, at);
}

void updatePlan(PromptState &state, const QJsonArray &items)
{
    state.planDone = 0;
    state.planTotal = 0;
    for (const auto &item : items) {
        const auto status = item.toObject().value("status").toString();
        if (status == u"completed" || status == u"in_progress" || status == u"pending") {
            ++state.planTotal;
            if (status == u"completed")
                ++state.planDone;
        }
    }
}

void codexEvent(PromptState &state, const QJsonObject &event, const QDateTime &at)
{
    const auto type = event.value("type").toString();
    const auto payload = event.value("payload").toObject();
    const auto kind = payload.value("type").toString();
    if (type == u"event_msg") {
        const auto turn = payload.value("turn_id").toString();
        const auto root = payload.value("root_turn_id").toString();
        if (!root.isEmpty() && !turn.isEmpty() && root != turn)
            return;
        if (kind == u"task_started") {
            begin(state, at, turn);
            return;
        }
        if (!turn.isEmpty() && !state.turn.isEmpty() && state.turn != turn)
            return;
        if (kind == u"plan_update" && running(state.phase))
            updatePlan(state, payload.value("plan").toArray());
        else if (kind == u"task_complete")
            transition(state, PromptPhase::Finished, at);
        else if (kind == u"turn_aborted" || kind == u"task_aborted")
            transition(state, PromptPhase::Stopped, at);
        else if (kind == u"task_failed" || kind == u"turn_failed")
            transition(state, PromptPhase::Failed, at);
        else if (running(state.phase) && kind == u"token_count")
            state.updated = qMax(state.updated, at);
        return;
    }

    if (type != u"response_item" || !running(state.phase))
        return;
    const auto call = payload.value("call_id").toString();
    if (kind == u"function_call" || kind == u"custom_tool_call")
        startTool(state, call, at);
    else if (kind == u"function_call_output" || kind == u"custom_tool_call_output")
        finishTool(state, call, at);
    else if (kind == u"message" && payload.value("role").toString() == u"assistant" && state.tools.isEmpty())
        transition(state, PromptPhase::Writing, at);
    else if (kind == u"reasoning" && state.tools.isEmpty())
        transition(state, PromptPhase::Working, at);
}

bool isInterrupt(const QString &text)
{
    return text.startsWith(u"[Request interrupted by user");
}

void claudeEvent(PromptState &state, const QJsonObject &event, const QDateTime &at)
{
    if (event.value("isSidechain").toBool() || event.value("isMeta").toBool())
        return;
    const auto type = event.value("type").toString();
    const auto message = event.value("message").toObject();
    const auto content = message.value("content");
    const auto blocks = content.toArray();
    if (type == u"user") {
        bool prompt = !content.toString().trimmed().isEmpty();
        bool interrupted = isInterrupt(content.toString());
        bool receivedTool = false;
        for (const auto &entry : blocks) {
            const auto block = entry.toObject();
            if (block.value("type").toString() == u"tool_result") {
                receivedTool = true;
                if (running(state.phase))
                    finishTool(state, block.value("tool_use_id").toString(), at);
            } else if (block.value("type").toString() == u"text") {
                const auto text = block.value("text").toString();
                prompt |= !text.trimmed().isEmpty();
                interrupted |= isInterrupt(text);
            }
        }
        if (interrupted)
            transition(state, PromptPhase::Stopped, at);
        else if (prompt && !receivedTool)
            begin(state, at);
        return;
    }

    if (type == u"assistant") {
        if (event.value("isApiErrorMessage").toBool()) {
            transition(state, PromptPhase::Failed, at);
            return;
        }
        const auto stop = message.value("stop_reason").toString();
        bool writing = content.isString();
        for (const auto &entry : blocks) {
            const auto block = entry.toObject();
            const auto kind = block.value("type").toString();
            if (kind == u"tool_use" && running(state.phase)) {
                if (block.value("name").toString() == u"TodoWrite")
                    updatePlan(state, block.value("input").toObject().value("todos").toArray());
                startTool(state, block.value("id").toString(), at);
            }
            writing |= kind == u"text";
        }
        if ((stop == u"end_turn" || stop == u"stop_sequence") && writing)
            transition(state, PromptPhase::Finished, at);
        else if (running(state.phase) && state.tools.isEmpty())
            transition(state, writing ? PromptPhase::Writing : PromptPhase::Working, at);
        return;
    }

    if (type == u"system" && event.value("subtype").toString() == u"stop_hook_summary") {
        if (event.value("preventedContinuation").toBool() && state.started.isValid())
            transition(state, PromptPhase::Working, at);
        else if (running(state.phase))
            transition(state, PromptPhase::Finished, at);
    } else if (type == u"system" && event.value("subtype").toString() == u"turn_duration" && running(state.phase)) {
        transition(state, PromptPhase::Finished, at);
    } else if ((type == u"api-request" || type == u"progress") && running(state.phase)) {
        state.updated = qMax(state.updated, at);
    }
}

QString phaseName(PromptPhase phase)
{
    switch (phase) {
    case PromptPhase::Working: return QStringLiteral("working");
    case PromptPhase::Tools: return QStringLiteral("tools");
    case PromptPhase::Writing: return QStringLiteral("writing");
    case PromptPhase::Approval: return QStringLiteral("approval");
    case PromptPhase::Finished: return QStringLiteral("finished");
    case PromptPhase::Stopped: return QStringLiteral("stopped");
    case PromptPhase::Failed: return QStringLiteral("failed");
    default: return {};
    }
}

void appendActivity(PromptScan &scan, const PromptState &state, const QString &source, const QDateTime &now)
{
    if (state.phase == PromptPhase::Inactive || !state.updated.isValid() || state.updated < now.addSecs(-15 * 60))
        return;
    const bool active = running(state.phase);
    if (!active && state.updated.secsTo(now) > 300)
        return;
    scan.activities.append(QVariantMap{
        {"source", source}, {"project", state.project}, {"phase", phaseName(state.phase)}, {"active", active},
        {"session", state.session}, {"cwd", state.cwd}, {"model", state.model},
        {"started", state.started.isValid() ? state.started.toMSecsSinceEpoch() : 0},
        {"updated", state.updated.toMSecsSinceEpoch()}, {"tools", state.completedTools},
        {"planDone", state.planDone}, {"planTotal", state.planTotal},
    });
}

bool geminiText(const QJsonValue &value)
{
    if (value.isString())
        return !value.toString().trimmed().isEmpty();
    const auto parts = value.toArray();
    return std::any_of(parts.begin(), parts.end(), [](const QJsonValue &value) {
        const auto part = value.toObject();
        return !part.value("thought").toBool() && !part.value("text").toString().trimmed().isEmpty();
    });
}

void scanGemini(PromptScan &scan, const QString &home, const QDateTime &now,
                const QHash<QString, PromptState> &previous)
{
    const auto files = geminiSessionFiles(home, now.addSecs(-15 * 60));
    if (files.isEmpty())
        return;
    const auto projects = geminiProjectPaths(home);
    for (const auto &file : files) {
        const auto path = file.absoluteFilePath();
        auto state = previous.value(path);
        if (state.modified != file.lastModified() || state.offset != file.size()) {
            const auto session = readGeminiSession(file);
            if (!session.valid || session.subagent)
                continue;

            state = {};
            state.modified = file.lastModified();
            state.offset = file.size();
            state.session = session.id;
            QSet<QString> completed;
            for (const auto &message : session.messages) {
                auto at = QDateTime::fromString(message.value("timestamp").toString(), Qt::ISODate);
                if (!at.isValid())
                    continue;
                const auto kind = message.value("type").toString();
                if (kind == u"user") {
                    begin(state, at, message.value("id").toString());
                    state.model.clear();
                    completed.clear();
                } else if (state.started.isValid() && kind == u"error") {
                    transition(state, PromptPhase::Failed, at);
                } else if (state.started.isValid() && kind == u"gemini") {
                    const auto model = message.value("model").toString();
                    if (!model.isEmpty())
                        state.model = model;
                    const auto tools = message.value("toolCalls").toArray();
                    bool approval = false;
                    for (const auto &entry : tools) {
                        const auto tool = entry.toObject();
                        const auto status = tool.value("status").toString();
                        approval |= status == u"awaiting_approval";
                        if (status == u"success" || status == u"error" || status == u"cancelled")
                            completed.insert(tool.value("id").toString());
                        at = qMax(at, QDateTime::fromString(tool.value("timestamp").toString(), Qt::ISODate));
                    }
                    state.completedTools = completed.size();
                    const auto phase = approval ? PromptPhase::Approval
                        : !tools.isEmpty() || !geminiText(message.value("content")) ? PromptPhase::Tools
                        : PromptPhase::Finished;
                    transition(state, phase, at);
                }
            }
        }
        auto projectDirectory = file.dir();
        projectDirectory.cdUp();
        const auto key = projectDirectory.dirName();
        state.cwd = projects.value(key);
        state.project = state.cwd.isEmpty() ? QString() : QFileInfo(state.cwd).fileName();
        scan.files.insert(path, state);
        appendActivity(scan, state, QStringLiteral("Gemini CLI"), now);
    }
}

void scanDirectory(PromptScan &scan, const QString &root, UsageProvider provider, const QDateTime &now,
                   const QHash<QString, PromptState> &previous)
{
    if (root.isEmpty())
        return;
    QDirIterator files(root, {QStringLiteral("*.jsonl")}, QDir::Files | QDir::Readable | QDir::NoSymLinks,
                       QDirIterator::Subdirectories);
    const auto recent = now.addSecs(-15 * 60);
    while (files.hasNext()) {
        const auto path = files.next();
        const auto info = files.fileInfo();
        if (info.lastModified() < recent || path.contains(QStringLiteral("/subagents/")))
            continue;
        auto state = previous.value(path);
        if (state.offset > info.size() || (state.offset == info.size() && state.modified != info.lastModified()))
            state = {};
        QFile file(path);
        if (info.size() != state.offset && file.open(QIODevice::ReadOnly) && file.seek(state.offset)) {
            while (file.pos() < info.size()) {
                const auto line = file.readLine();
                if (!line.endsWith('\n') || file.pos() > info.size())
                    break;
                state.offset = file.pos();
                const auto event = QJsonDocument::fromJson(line).object();
                readPromptEvent(state, provider, event);
            }
        }
        state.modified = info.lastModified();
        if (state.session.isEmpty() && provider == UsageProvider::Anthropic)
            state.session = info.completeBaseName();
        scan.files.insert(path, state);
        appendActivity(scan, state,
            provider == UsageProvider::OpenAI ? QStringLiteral("Codex") : QStringLiteral("Claude Code"), now);
    }
}
}

void readPromptEvent(PromptState &state, UsageProvider provider, const QJsonObject &event)
{
    const auto codex = provider == UsageProvider::OpenAI;
    const auto payload = event.value("payload").toObject();
    if (codex && event.value("type").toString() == u"session_meta")
        state.session = payload.value("id").toString();
    else if (!codex && state.session.isEmpty() && !event.value("isSidechain").toBool())
        state.session = event.value("sessionId").toString();
    const auto cwd = codex ? payload.value("cwd").toString() : event.value("cwd").toString();
    if (!cwd.isEmpty() && !event.value("isSidechain").toBool()) {
        state.cwd = cwd;
        state.project = QFileInfo(cwd).fileName();
    }
    const auto at = QDateTime::fromString(event.value("timestamp").toString(), Qt::ISODate);
    if (!at.isValid() || (state.started.isValid() && at < state.started))
        return;
    if (provider == UsageProvider::OpenAI)
        codexEvent(state, event, at);
    else
        claudeEvent(state, event, at);
}

PromptScan scanPrompts(const QString &codexSessions, const QString &claudeProjects, const QDateTime &now,
                       const QHash<QString, PromptState> &previous, const QString &gemini)
{
    PromptScan scan;
    scanDirectory(scan, codexSessions, UsageProvider::OpenAI, now, previous);
    scanDirectory(scan, claudeProjects, UsageProvider::Anthropic, now, previous);
    scanGemini(scan, gemini, now, previous);
    std::sort(scan.activities.begin(), scan.activities.end(), [](const QVariant &left, const QVariant &right) {
        const auto a = left.toMap();
        const auto b = right.toMap();
        if (a.value("active") != b.value("active"))
            return a.value("active").toBool();
        return a.value("updated").toLongLong() > b.value("updated").toLongLong();
    });
    return scan;
}
