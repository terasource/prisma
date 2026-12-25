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

QVariantList DayLog::rows(Entries sorted)
{
    std::stable_sort(sorted.begin(), sorted.end(), [](const Entry &a, const Entry &b) { return a.ms > b.ms; });
    QVariantList rows;
    for (const auto &entry : std::as_const(sorted))
        rows.append(QVariantMap{{"app", entry.app}, {"project", entry.project},
                                {"name", entry.project.isEmpty() ? QString() : QFileInfo(entry.project).fileName()},
                                {"seconds", int(entry.ms / 1000)}});
    return rows;
}

qint64 DayLog::total(const Entries &entries)
{
    qint64 sum = 0;
    for (const auto &entry : entries)
        sum += entry.ms;
    return sum;
}

// A project counts once, whichever program it is open in.
void DayLog::count(Entries &entries, const QString &app, const QString &project, qint64 ms)
{
    const auto match = std::find_if(entries.begin(), entries.end(), [&](const Entry &entry) {
        return entry.project == project && (!project.isEmpty() || entry.app == app);
    });
    if (match != entries.end())
        match->ms += ms;
    else
        entries.append({project.isEmpty() ? app : QString(), project, ms});
}

QVariantList DayLog::entries() const
{
    return rows(m_entries);
}

int DayLog::seconds() const
{
    return int(total(m_entries) / 1000);
}

QVariantList DayLog::week() const
{
    QVariantList days;
    for (int back = 6; back >= 0; --back) {
        const auto date = m_day.addDays(-back);
        days.append(QVariantMap{{"date", date.toString(Qt::ISODate)},
                                {"seconds", int((back ? total(m_past.value(date)) : total(m_entries)) / 1000)}});
    }
    return days;
}

QVariantList DayLog::weekEntries() const
{
    auto all = m_entries;
    for (const auto &day : m_past) {
        for (const auto &entry : day)
            count(all, entry.app, entry.project, entry.ms);
    }
    return rows(all);
}

void DayLog::turnTo(const QDate &day)
{
    if (!m_entries.isEmpty())
        m_past.insert(m_day, m_entries);
    m_entries.clear();
    m_day = day;
    m_past.removeIf([&day](auto past) { return past.key() <= day.addDays(-7) || past.key() >= day; });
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
        // The minutes before midnight still belong to the day that ended.
        const auto midnight = now.date().startOfDay();
        if (m_enabled && !m_idle && !m_locked && !m_app.isEmpty() && elapsed > 0 && elapsed <= longestGap && m_day.addDays(1) == now.date())
            count(m_entries, m_app, m_project, elapsed - midnight.msecsTo(now));
        turnTo(now.date());
        m_unsaved = true;
        elapsed = std::min(elapsed, m_day.startOfDay().msecsTo(now));
    }
    if (!m_enabled || m_idle || m_locked || m_app.isEmpty() || elapsed <= 0 || elapsed > longestGap)
        return;
    count(m_entries, m_app, m_project, elapsed);
    m_unsaved = true;
}

void DayLog::refresh()
{
    settle();
    save();
    Q_EMIT changed();
}

void DayLog::clear(bool wholeWeek)
{
    settle();
    m_entries.clear();
    if (wholeWeek)
        m_past.clear();
    m_unsaved = true;
    save();
    Q_EMIT changed();
}

void DayLog::load()
{
    QFile file(m_file);
    if (m_file.isEmpty() || !file.open(QIODevice::ReadOnly))
        return;
    const auto stored = QJsonDocument::fromJson(file.read(4 << 20)).object();
    const auto read = [](const QJsonObject &day) {
        Entries entries;
        for (const auto &value : day.value("entries").toArray()) {
            const auto row = value.toObject();
            const Entry entry{row.value("app").toString(), row.value("project").toString(),
                              qint64(row.value("seconds").toDouble()) * 1000};
            if (entry.ms > 0 && entry.ms <= 86400000 && entry.app.isEmpty() != entry.project.isEmpty())
                entries.append(entry);
        }
        return entries;
    };
    const auto today = m_day;
    for (const auto &value : stored.value("past").toArray()) {
        const auto day = value.toObject();
        const auto date = QDate::fromString(day.value("date").toString(), Qt::ISODate);
        if (date.isValid())
            m_past.insert(date, read(day));
    }
    const auto last = QDate::fromString(stored.value("date").toString(), Qt::ISODate);
    if (!last.isValid() || last > today) {
        m_past.clear();
        return;
    }
    m_day = last;
    m_entries = read(stored);
    if (last != today) {
        turnTo(today);
        m_unsaved = true;
    }
}

void DayLog::save()
{
    if (!m_unsaved || m_file.isEmpty())
        return;
    const auto write = [](const QDate &date, const Entries &entries) {
        QJsonArray rows;
        for (const auto &entry : entries)
            rows.append(QJsonObject{{"app", entry.app}, {"project", entry.project}, {"seconds", double(entry.ms / 1000)}});
        return QJsonObject{{"date", date.toString(Qt::ISODate)}, {"entries", rows}};
    };
    QJsonArray past;
    for (auto day = m_past.cbegin(); day != m_past.cend(); ++day)
        past.append(write(day.key(), day.value()));
    auto document = write(m_day, m_entries);
    document.insert("past", past);
    QDir().mkpath(QFileInfo(m_file).path());
    QSaveFile file(m_file);
    if (!file.open(QIODevice::WriteOnly))
        return;
    file.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    file.write(QJsonDocument(document).toJson(QJsonDocument::Compact));
    m_unsaved = !file.commit();
}
