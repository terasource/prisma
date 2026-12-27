#pragma once

#include <QDateTime>
#include <QString>
#include <QTimeZone>

// Manual time entry is an explicit same-day interval. Never infer tomorrow
// or silently resolve a gap/fold in the local time zone.
namespace PlannerLocalTime {
// Keep a floating/local wall time on Qt's platform-local conversion path,
// which is also the path used when displaying a persisted epoch. The named
// systemTimeZone() backend may disagree with the platform (e.g. POSIX TZ
// offsets); interpreting a floating value through that backend can shift it.
inline QDateTime exactWallTime(const QDate &day, const QTime &time, const QTimeZone &zone)
{
    if (!zone.isValid()) return {};
    const QDateTime instant(day, time, zone, QDateTime::TransitionResolution::Reject);
    if (!instant.isValid()) return {};
    const auto roundTrip = QDateTime::fromMSecsSinceEpoch(instant.toMSecsSinceEpoch(), zone);
    // Never silently normalize a nonexistent, repeated or otherwise
    // unrepresentable wall time (for example an incompatible leap-second TZ).
    return instant.date() == day && instant.time() == time
        && roundTrip.date() == day && roundTrip.time() == time ? instant : QDateTime();
}
struct Interval {
    qint64 at = 0, endsAt = 0;
    QString error;
};
inline Interval sameDay(const QString &date, const QString &startTime, const QString &endTime,
                        const QTimeZone &zone)
{
    const QDate day = QDate::fromString(date, Qt::ISODate);
    const QTime start = QTime::fromString(startTime, "HH:mm"), end = QTime::fromString(endTime, "HH:mm");
    if (!day.isValid() || day.toString(Qt::ISODate) != date || !start.isValid() || !end.isValid()
        || start.toString("HH:mm") != startTime || end.toString("HH:mm") != endTime)
        return {0,0,QStringLiteral("format")};
    if (end <= start) return {0,0,QStringLiteral("order")};
    const auto begin = exactWallTime(day, start, zone);
    const auto finish = exactWallTime(day, end, zone);
    if (!begin.isValid() || !finish.isValid()) return {0,0,QStringLiteral("zone")};
    const qint64 at = begin.toMSecsSinceEpoch(), endsAt = finish.toMSecsSinceEpoch();
    // A conventional local day may be 25 elapsed hours at a fall-back.
    if (endsAt <= at || endsAt-at > 25LL*60*60*1000) return {0,0,QStringLiteral("duration")};
    return {at,endsAt,{}};
}
}
