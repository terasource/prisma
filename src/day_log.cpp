#include "day_log.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <algorithm>

namespace {
constexpr int interval = 60000;
// A longer gap between two ticks means the computer slept.
constexpr qint64 longestGap = 2 * interval + 30000;
}

DayLog::DayLog(const QString &file, bool enabled, QObject *parent, Clock clock)
    : QObject(parent), m_file(file), m_clock(clock ? std::move(clock) : Clock([] { return QDateTime::currentDateTime(); })),
      m_enabled(enabled)
{
    m_mark = m_clock();
    m_day = m_mark.date();
    load();
    m_timer.setInterval(interval);
    connect(&m_timer, &QTimer::timeout, this, &DayLog::refresh);
    if (m_enabled && !m_file.isEmpty())
        m_timer.start();
}

DayLog::~DayLog()
{
    settle();
    save();
}

void DayLog::setEnabled(bool enabled)
{
    if (enabled == m_enabled)
        return;
    settle();
    save();
    m_enabled = enabled;
    if (enabled && !m_file.isEmpty())
        m_timer.start();
    else
        m_timer.stop();
    Q_EMIT enabledChanged(enabled);
    Q_EMIT changed();
}

QVariantList DayLog::entries() const
{
    auto sorted = m_entries;
    std::stable_sort(sorted.begin(), sorted.end(), [](const Entry &a, const Entry &b) { return a.ms > b.ms; });
    QVariantList rows;
    for (const auto &entry : sorted)
        rows.append(QVariantMap{{"app", entry.app}, {"project", entry.project},
                                {"name", entry.project.isEmpty() ? QString() : QFileInfo(entry.project).fileName()},
                                {"seconds", int(entry.ms / 1000)}});
    return rows;
}

int DayLog::seconds() const
{
    qint64 total = 0;
    for (const auto &entry : m_entries)
        total += entry.ms;
    return int(total / 1000);
}

void DayLog::setForeground(const QString &app, const QString &projectPath)
{
    if (app == m_app && projectPath == m_project)
        return;
    settle();
    m_app = app;
    m_project = projectPath;
}

void DayLog::setIdle(bool idle)
{
    settle();
    m_idle = idle;
}

void DayLog::setLocked(bool locked)
{
    settle();
    m_locked = locked;
}

void DayLog::settle()
{
    const auto now = m_clock();
    auto elapsed = m_mark.msecsTo(now);
    m_mark = now;
    if (now.date() != m_day) {
        m_day = now.date();
        m_entries.clear();
        m_unsaved = true;
        elapsed = std::min(elapsed, m_day.startOfDay().msecsTo(now));
    }
    if (!m_enabled || m_idle || m_locked || m_app.isEmpty() || elapsed <= 0 || elapsed > longestGap)
        return;
    // A project counts once, whichever program it is open in.
    const auto match = std::find_if(m_entries.begin(), m_entries.end(), [this](const Entry &entry) {
        return entry.project == m_project && (!m_project.isEmpty() || entry.app == m_app);
    });
    if (match != m_entries.end())
        match->ms += elapsed;
    else
        m_entries.append({m_project.isEmpty() ? m_app : QString(), m_project, elapsed});
    m_unsaved = true;
}

void DayLog::refresh()
{
    settle();
    save();
    Q_EMIT changed();
}

void DayLog::clear()
{
    settle();
    m_entries.clear();
    m_unsaved = true;
    save();
    Q_EMIT changed();
}

void DayLog::load()
{
    QFile file(m_file);
    if (m_file.isEmpty() || !file.open(QIODevice::ReadOnly))
        return;
    const auto stored = QJsonDocument::fromJson(file.read(1 << 20)).object();
    if (stored.value("date").toString() != m_day.toString(Qt::ISODate))
        return;
    for (const auto &value : stored.value("entries").toArray()) {
        const auto row = value.toObject();
        const Entry entry{row.value("app").toString(), row.value("project").toString(),
                          qint64(row.value("seconds").toDouble()) * 1000};
        if (entry.ms > 0 && entry.ms <= 86400000 && entry.app.isEmpty() != entry.project.isEmpty())
            m_entries.append(entry);
    }
}

void DayLog::save()
{
    if (!m_unsaved || m_file.isEmpty())
        return;
    QJsonArray rows;
    for (const auto &entry : m_entries)
        rows.append(QJsonObject{{"app", entry.app}, {"project", entry.project}, {"seconds", double(entry.ms / 1000)}});
    QDir().mkpath(QFileInfo(m_file).path());
    QSaveFile file(m_file);
    if (!file.open(QIODevice::WriteOnly))
        return;
    file.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    file.write(QJsonDocument(QJsonObject{{"date", m_day.toString(Qt::ISODate)}, {"entries", rows}}).toJson(QJsonDocument::Compact));
    m_unsaved = !file.commit();
}
