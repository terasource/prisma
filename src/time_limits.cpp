#include "time_limits.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <algorithm>
#include <utility>

namespace {
constexpr int interval = 20000;
constexpr qint64 longestGap = 2 * interval + 30000; // Longer than that the computer slept.

int stage(qint64 ms, int minutes)
{
    const auto over = ms - qint64(minutes) * 60000;
    if (over >= 0)
        return 2 + int(over / (15 * 60000));
    return minutes > 10 && over >= -5 * 60000 ? 1 : 0;
}
}

TimeLimits::TimeLimits(const QString &file, QObject *parent, Clock clock)
    : QObject(parent), m_file(file), m_clock(clock ? std::move(clock) : Clock([] { return QDateTime::currentDateTime(); }))
{
    m_mark = m_clock();
    m_day = m_mark.date();
    load();
    m_timer.setInterval(interval);
    connect(&m_timer, &QTimer::timeout, this, &TimeLimits::refresh);
    if (!m_rules.isEmpty())
        m_timer.start();
}

TimeLimits::~TimeLimits()
{
    blockSignals(true);
    settle();
    save();
}

bool TimeLimits::matches(const QString &name, const QString &wanted, const QString &app, const QString &title)
{
    if (!wanted.isEmpty())
        return wanted.compare(app, Qt::CaseInsensitive) == 0;
    static const QRegularExpression browser(QStringLiteral("chrom|firefox|librewolf|brave|vivaldi|opera|edge|zen|browser"),
                                            QRegularExpression::CaseInsensitiveOption);
    return !name.isEmpty() && (app.contains(name, Qt::CaseInsensitive)
                               || (browser.match(app).hasMatch() && title.contains(name, Qt::CaseInsensitive)));
}

QVariantList TimeLimits::rules() const
{
    QVariantList list;
    for (const auto &rule : m_rules)
        list.append(QVariantMap{{"name", rule.name}, {"app", rule.app}, {"minutes", rule.minutes}, {"seconds", int(rule.ms / 1000)}});
    return list;
}

void TimeLimits::settle()
{
    const auto now = m_clock();
    auto elapsed = m_mark.msecsTo(now);
    m_mark = now;
    if (now.date() != m_day) {
        m_day = now.date();
        elapsed = std::min(elapsed, m_day.startOfDay().msecsTo(now));
        for (auto &rule : m_rules) {
            rule.ms = 0;
            rule.told = 0;
        }
    }
    if (m_idle || m_locked || m_app.isEmpty() || elapsed <= 0 || elapsed > longestGap)
        return;
    QList<std::pair<QString, std::pair<int, int>>> news;
    for (auto &rule : m_rules) {
        if (!matches(rule.name, rule.app, m_app, m_title))
            continue;
        rule.ms += elapsed;
        const int now = stage(rule.ms, rule.minutes);
        if (now > rule.told)
            news.append({rule.name, {rule.minutes, now == 1 ? 5 : now == 2 ? 0 : -15 * (now - 2)}});
        rule.told = now;
    }
    for (const auto &entry : std::as_const(news))
        Q_EMIT reached(entry.first, entry.second.first, entry.second.second);
}

void TimeLimits::setForeground(const QString &app, const QString &title)
{
    if (app == m_app && title == m_title)
        return;
    settle();
    m_app = app;
    m_title = title;
}

void TimeLimits::setIdle(bool idle)
{
    settle();
    m_idle = idle;
}

void TimeLimits::setLocked(bool locked)
{
    settle();
    m_locked = locked;
}

void TimeLimits::set(const QString &name, const QString &app, int minutes)
{
    const auto plain = name.simplified().left(60);
    if (plain.isEmpty())
        return;
    settle();
    const auto known = std::find_if(m_rules.begin(), m_rules.end(), [&](const Rule &rule) {
        return rule.app == app && rule.name.compare(plain, Qt::CaseInsensitive) == 0;
    });
    if (minutes <= 0) {
        if (known != m_rules.end())
            m_rules.erase(known);
    } else if (known != m_rules.end()) {
        known->minutes = std::min(minutes, 1440);
        // With more time there may be something to tell again.
        known->told = std::min(known->told, stage(known->ms, known->minutes));
    } else if (m_rules.size() < 20) {
        m_rules.append({plain, app, std::min(minutes, 1440), 0, 0});
    }
    if (m_rules.isEmpty())
        m_timer.stop();
    else if (!m_timer.isActive())
        m_timer.start();
    save();
    Q_EMIT changed();
}

void TimeLimits::refresh()
{
    settle();
    save();
    Q_EMIT changed();
}

void TimeLimits::load()
{
    QFile file(m_file);
    if (m_file.isEmpty() || !file.open(QIODevice::ReadOnly))
        return;
    const auto stored = QJsonDocument::fromJson(file.read(1 << 20)).object();
    const bool today = QDate::fromString(stored.value("date").toString(), Qt::ISODate) == m_day;
    for (const auto &value : stored.value("rules").toArray()) {
        const auto row = value.toObject();
        Rule rule{row.value("name").toString(), row.value("app").toString(), row.value("minutes").toInt(), 0, 0};
        if (rule.name.isEmpty() || rule.minutes <= 0 || m_rules.size() >= 20)
            continue;
        if (today) {
            rule.ms = std::clamp(qint64(row.value("seconds").toDouble()), qint64(0), qint64(86400)) * 1000;
            rule.told = stage(rule.ms, rule.minutes);
        }
        m_rules.append(rule);
    }
}

void TimeLimits::save()
{
    if (m_file.isEmpty() || (m_rules.isEmpty() && !QFile::exists(m_file)))
        return;
    QJsonArray rows;
    for (const auto &rule : std::as_const(m_rules))
        rows.append(QJsonObject{{"name", rule.name}, {"app", rule.app}, {"minutes", rule.minutes}, {"seconds", double(rule.ms / 1000)}});
    QDir().mkpath(QFileInfo(m_file).path());
    QSaveFile file(m_file);
    if (!file.open(QIODevice::WriteOnly))
        return;
    file.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    file.write(QJsonDocument(QJsonObject{{"date", m_day.toString(Qt::ISODate)}, {"rules", rows}}).toJson(QJsonDocument::Compact));
    file.commit();
}
