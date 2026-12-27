#pragma once

#include <QCryptographicHash>
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QMap>
#include <QUrl>
#include <QVariantList>

namespace AgentStatusFeed {
constexpr int maxBytes = 64 * 1024;
constexpr qint64 maxAge = 5 * 60 * 1000;
constexpr qint64 maxObservedDuration = 7LL * 24 * 60 * 60 * 1000;
struct Result { QVariantList rows; QString status; };
inline bool validPath(const QString &path)
{
    const QFileInfo info(path);
    return info.isAbsolute() && !path.startsWith("//") && !path.startsWith("\\\\")
        && !info.isSymLink() && info.suffix().compare("json", Qt::CaseInsensitive) == 0;
}
// Optional labels are intentionally not event texts, commands, paths or URLs.
// Invalid optional metadata is omitted, preserving the v1 status contract.
inline QString safeObservationLabel(const QJsonValue &value, qsizetype maximum)
{
    if (!value.isString()) return {};
    const auto text = value.toString().trimmed();
    if (text.isEmpty() || text.size() > maximum) return {};
    for (const auto c : text)
        if (!c.isPrint() || c.category() == QChar::Other_Format || QStringLiteral("<>&/\\@=:").contains(c)) return {};
    return text;
}
inline Result parse(const QByteArray &bytes, qint64 now)
{
    if (bytes.isEmpty() || bytes.size() > maxBytes) return {{}, "invalid"};
    const auto root = QJsonDocument::fromJson(bytes).object();
    if (root.value("version").toInt() != 1 || !root.value("agents").isArray()) return {{}, "invalid"};
    const auto entries = root.value("agents").toArray();
    if (entries.size() > 32) return {{}, "invalid"};
    QSet<QString> identities, conflictingWorkspaces;
    QMap<QString, QString> workspaceLabels;
    QVariantList rows;
    const QRegularExpression idPattern(QStringLiteral("\\A[A-Za-z0-9_.-]{1,64}\\z"));
    for (const auto &entry : entries) {
        const auto item = entry.toObject();
        const auto id = item.value("id").toString();
        const auto label = item.value("label").toString().trimmed();
        const auto state = item.value("state").toString();
        const auto updated = item.value("updatedAt").toInteger();
        if (!idPattern.match(id).hasMatch() || identities.contains(id) || label.isEmpty() || label.size() > 48
            || updated <= 0 || updated > now + 60000 || !QSet<QString>{"running", "question", "approval", "finished", "failed"}.contains(state))
            return {{}, "invalid"};
        for (const auto c : label) if (!c.isPrint() || c == '<' || c == '>' || c == '&') return {{}, "invalid"};
        identities.insert(id);
        if (updated <= now - maxAge) continue;
        // A feed ID is not proof of ownership of a real provider session. It is
        // never exposed raw and cannot be used to route or authorize anything.
        const auto digest = QCryptographicHash::hash(id.toUtf8(), QCryptographicHash::Sha256).toHex();
        QVariantMap row{{"source", QStringLiteral("Agent")}, {"project", label},
            {"session", QStringLiteral("feed:") + QString::fromLatin1(digest)},
            {"phase", state}, {"active", state != "finished" && state != "failed"}, {"updated", updated},
            {"agentFeed", true}, {"actionable", false}};
        const auto provider = item.value("provider").toString();
        if (QSet<QString>{"codex", "claude", "gemini", "other"}.contains(provider)) row.insert("agentProvider", provider);
        const auto task = safeObservationLabel(item.value("task"), 96);
        if (!task.isEmpty()) row.insert("agentTask", task);
        const auto started = item.value("startedAt").toInteger(-1);
        if (started > 0 && started <= updated && updated - started <= maxObservedDuration)
            row.insert("agentElapsedMs", updated - started);
        const auto workspace = item.value("workspace").toObject();
        const auto workspaceId = workspace.value("id").toString();
        const auto workspaceLabel = safeObservationLabel(workspace.value("label"), 48);
        if (workspace.size() == 2 && idPattern.match(workspaceId).hasMatch() && !workspaceLabel.isEmpty()) {
            const auto key = QString::fromLatin1(QCryptographicHash::hash("workspace:" + workspaceId.toUtf8(), QCryptographicHash::Sha256).toHex());
            const auto previous = workspaceLabels.value(key);
            if (!previous.isEmpty() && previous != workspaceLabel) conflictingWorkspaces.insert(key);
            workspaceLabels.insert(key, workspaceLabel);
            row.insert("agentWorkspaceKey", key);
            row.insert("agentWorkspaceLabel", workspaceLabel);
        }
        rows.append(row);
    }
    for (auto &entry : rows) {
        auto row = entry.toMap();
        if (conflictingWorkspaces.contains(row.value("agentWorkspaceKey").toString())) {
            row.remove("agentWorkspaceKey"); row.remove("agentWorkspaceLabel"); entry = row;
        }
    }
    return {rows, rows.isEmpty() && !entries.isEmpty() ? QStringLiteral("stale") : QStringLiteral("ready")};
}
inline Result readLocal(const QString &path, qint64 now)
{
    const QFileInfo info(path);
    if (!validPath(path) || !info.isFile()) return {{}, "unavailable"};
    if (info.size() > maxBytes) return {{}, "invalid"};
    if (info.lastModified().toMSecsSinceEpoch() <= now - maxAge) return {{}, "stale"};
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return {{}, "unavailable"};
    return parse(file.read(maxBytes + 1), now);
}
}
