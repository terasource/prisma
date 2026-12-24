#include "usage_limits.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>

UsageLimits::UsageLimits(bool live, QObject *parent) : QObject(parent)
{
    if (!live)
        return;
    connect(&m_timer, &QTimer::timeout, this, &UsageLimits::refresh);
    m_timer.start(60000);
    QTimer::singleShot(0, this, &UsageLimits::refresh);
}

void UsageLimits::refresh()
{
    const auto home = qEnvironmentVariable("T3CODE_HOME", QDir::home().filePath(QStringLiteral(".t3")));
    const auto limits = read(QDir(home).filePath(QStringLiteral("caches")), QDateTime::currentMSecsSinceEpoch());
    if (limits != m_limits) {
        m_limits = limits;
        Q_EMIT limitsChanged();
    }
}

QVariantList UsageLimits::read(const QString &directory, qint64 now)
{
    // A provider can have several accounts; the most recently checked one speaks for it.
    QMap<QString, QPair<qint64, QVariantMap>> latest;
    const auto files = QDir(directory).entryInfoList({QStringLiteral("*.json")}, QDir::Files | QDir::Readable);
    for (const auto &info : files) {
        const auto name = info.completeBaseName();
        const auto source = name.startsWith(u"claudeAgent") ? QStringLiteral("Claude Code")
            : name.startsWith(u"codex") ? QStringLiteral("Codex")
            : name.startsWith(u"antigravity") ? QStringLiteral("Antigravity") : QString();
        QFile file(info.filePath());
        if (source.isEmpty() || info.size() > 8 * 1024 * 1024 || !file.open(QIODevice::ReadOnly))
            continue;
        const auto usage = QJsonDocument::fromJson(file.readAll()).object().value("usageLimits").toObject();
        if (usage.isEmpty())
            continue;
        const auto checked = QDateTime::fromString(usage.value("checkedAt").toString(), Qt::ISODateWithMs).toMSecsSinceEpoch();
        QVariantList windows;
        for (const auto &value : usage.value("windows").toArray()) {
            const auto window = value.toObject();
            const auto resets = QDateTime::fromString(window.value("resetsAt").toString(), Qt::ISODateWithMs);
            // Past its reset time the recorded share no longer says anything.
            if (!window.value("usedPercent").isDouble() || !resets.isValid() || resets.toMSecsSinceEpoch() <= now)
                continue;
            windows.append(QVariantMap{{"used", qBound(0, qRound(window.value("usedPercent").toDouble()), 100)},
                {"resetsAt", resets.toMSecsSinceEpoch()}, {"minutes", window.value("windowDurationMins").toInt()},
                {"label", window.value("label").toString().left(60)}});
        }
        const bool unavailable = !usage.value("unavailable").toObject().isEmpty();
        if (windows.isEmpty() && !unavailable)
            continue;
        const auto previous = latest.constFind(source);
        if (previous == latest.cend() || checked > previous->first)
            latest.insert(source, {checked, {{"source", source}, {"windows", windows}, {"checkedAt", checked},
                                             {"unavailable", windows.isEmpty()}}});
    }
    QVariantList rows;
    for (const auto &entry : std::as_const(latest))
        rows.append(entry.second);
    return rows;
}
