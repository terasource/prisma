#include "build_status.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QMap>
#include <algorithm>

namespace BuildStatus {
namespace {
constexpr int maxRunning = 8, maxFinished = 16;
constexpr qint64 maxHistoryBytes = 64 * 1024, staleMs = 30000;
const QRegularExpression validLog(QStringLiteral("\\A[0-9a-f]{32}\\.log\\z"));
QJsonObject load(const QString &path, qint64 maximum)
{
    const QFileInfo info(path);
    QFile file(path);
    if (!info.isFile() || info.isSymLink() || info.size() > maximum || !file.open(QIODevice::ReadOnly)) return {};
    const auto bytes = file.read(maximum + 1);
    if (bytes.size() > maximum) return {};
    return QJsonDocument::fromJson(bytes).object();
}
QVariantMap record(const QJsonObject &item, qint64 now, bool modern)
{
    const auto kind = item.value("kind").toString();
    const auto name = item.value("project").toString();
    const auto duration = item.value("durationMs").toInteger(-1);
    const auto log = item.value("log").toString();
    if (item.value("version").toInt() != (modern ? 2 : 1) || (kind != "build" && kind != "test") || name.isEmpty() || name.size() > 120
        || duration < 0 || duration > 366LL*24*60*60*1000 || !validLog.match(log).hasMatch()) return {};
    for (const auto c : name) if (!c.isPrint() || c == '<' || c == '>' || c == '&') return {};
    QVariantMap result{{"kind", kind}, {"project", name}, {"durationMs", duration}, {"log", log}};
    if (modern) {
        const auto id = item.value("runId").toString();
        const auto state = item.value("state").toString();
        const auto started = item.value("startedAt").toInteger(-1), updated = item.value("updatedAt").toInteger(-1);
        if (id + ".log" != log || started <= 0 || updated < started || updated > now + 1000) return {};
        result.insert("startedAt", started); result.insert("updatedAt", updated); result.insert("runId", id);
        if (state == "running") {
            if (updated <= now - staleMs || item.contains("exitCode") || item.contains("finishedAt")) return {};
            result.remove("log"); // No live-log routing from an uncompleted run.
            result.insert("state", state);
            return result;
        }
        if (state != "finished" || item.value("finishedAt").toInteger(-1) < started) return {};
    }
    const auto code = item.value("exitCode").toInt(-1000);
    const auto finished = item.value("finishedAt").toInteger(-1);
    if (code < -255 || code > 255 || finished <= 0 || finished > now + 1000) return {};
    result.insert("exitCode", code); result.insert("finishedAt", finished); result.insert("state", "finished");
    return result;
}
}
Snapshot read(const QString &directory, const QString &projectPath, qint64 now)
{
    const QFileInfo base(directory);
    if (!base.isDir() || base.isSymLink()) return {};
    QDir scope(directory);
    if (!projectPath.isEmpty()) {
        const QFileInfo project(projectPath);
        const auto groups = scope.filePath("projects");
        const auto canonical = project.canonicalFilePath();
        if (!project.isAbsolute() || !project.isDir() || canonical.isEmpty() || QFileInfo(groups).isSymLink()) return {};
        const auto key = QCryptographicHash::hash(QFile::encodeName(canonical), QCryptographicHash::Sha256).toHex();
        const auto folder = QDir(groups).filePath(QString::fromLatin1(key));
        if (!QFileInfo(folder).isDir() || QFileInfo(folder).isSymLink()) return {};
        scope = QDir(folder);
    }
    Snapshot snapshot;
    const auto index = load(scope.filePath("history-v2.json"), maxHistoryBytes);
    const auto rows = index.value("runs").toArray();
    if (index.value("version").toInt() == 2 && rows.size() <= maxRunning + maxFinished) {
        QMap<QString,int> counts;
        for (const auto &entry : rows) ++counts[entry.toObject().value("runId").toString()];
        for (const auto &entry : rows) {
            auto row = record(entry.toObject(), now, true);
            const auto id = row.value("runId").toString();
            if (row.isEmpty() || counts.value(id) != 1) continue;
            if (row.value("state") == "running") {
                if (snapshot.running.size() < maxRunning) snapshot.running.append(row);
            } else if (snapshot.history.size() < maxFinished) snapshot.history.append(row);
        }
    }
    // Compatibility with existing producer records, including a missing or
    // interrupted history index. Never fall back to global for a project.
    for (const auto &name : {"latest-build.json", "latest-test.json", "latest.json"}) {
        const auto row = record(load(scope.filePath(QString::fromLatin1(name)), 8192), now, false);
        if (row.isEmpty() || (QString::fromLatin1(name) != "latest.json" && QString::fromLatin1(name) != "latest-" + row.value("kind").toString() + ".json")) continue;
        const auto log = row.value("log").toString();
        const auto duplicate = std::any_of(snapshot.history.cbegin(), snapshot.history.cend(), [&log](const QVariant &v) { return v.toMap().value("log").toString() == log; });
        if (!duplicate) snapshot.history.append(row);
    }
    std::stable_sort(snapshot.history.begin(), snapshot.history.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value("finishedAt").toLongLong() > b.toMap().value("finishedAt").toLongLong();
    });
    for (const auto &kind : {"build", "test"}) {
        const auto key = QString::fromLatin1(kind);
        const auto row = std::find_if(snapshot.history.cbegin(), snapshot.history.cend(), [&key](const QVariant &v) { return v.toMap().value("kind").toString() == key; });
        if (row != snapshot.history.cend()) snapshot.latest.append(*row);
    }
    snapshot.running.removeIf([&snapshot](const QVariant &active) {
        const auto log = active.toMap().value("runId").toString() + ".log";
        return std::any_of(snapshot.history.cbegin(), snapshot.history.cend(), [&log](const QVariant &row) { return row.toMap().value("log").toString() == log; });
    });
    // Legacy latest of a rare kind may lie beyond the bounded recent history;
    // its exact reference remains authorized through the separate latest list.
    snapshot.history = snapshot.history.mid(0, maxFinished);
    std::stable_sort(snapshot.running.begin(), snapshot.running.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value("startedAt").toLongLong() > b.toMap().value("startedAt").toLongLong();
    });
    return snapshot;
}
QString logPath(const QString &directory, const QString &name, const Snapshot &snapshot)
{
    if (!validLog.match(name).hasMatch() || QFileInfo(directory).isSymLink()) return {};
    const auto allowed = [&name](const QVariantList &rows) { return std::any_of(rows.cbegin(), rows.cend(), [&name](const QVariant &row) { return row.toMap().value("log").toString() == name; }); };
    if (!allowed(snapshot.latest) && !allowed(snapshot.history)) return {};
    const QDir folder(directory);
    const QFileInfo log(folder.filePath("logs/" + name)), base(folder.filePath("logs"));
    if (base.isSymLink() || !base.isDir() || log.isSymLink() || !log.isFile() || !log.isReadable()
        || log.canonicalPath() != base.canonicalFilePath()) return {};
    return log.absoluteFilePath();
}
}
