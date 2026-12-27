#include "planner.h"
#include "planner_ics.h"
#include "planner_local_time.h"
#include <QDateTime>
#include <QFile>
#include <QSettings>
#include <QTemporaryDir>
#include <QTest>
#include <QTimeZone>

class PlannerIcsTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void timedAndAllDay();
    void skippedEvents();
    void invalidFiles();
    void explicitImport();
    void sourceClassificationDoesNotModifyRecords();
    void optionalManualTimedEvent();
    void manualTimeRejectsAmbiguousAndMissingWallTimes();
    void finiteRecurrence();
    void recurrenceSafety();
    void recurrenceDeduplication();
    void detachedTimedExceptions();
    void detachedAllDayAndFloating();
    void floatingLocalRoundTrip();
    void detachedExceptionSafety();
    void detachedImportRemainsAddOnly();
};
namespace {
QByteArray calendar(const QByteArray &body)
{
    return "BEGIN:VCALENDAR\r\nVERSION:2.0\r\n" + body + "END:VCALENDAR\r\n";
}
const QByteArray fixture = calendar(
    "BEGIN:VEVENT\r\nUID:timed@example.test\r\nSUMMARY:Lab\\, review\r\n continuation\r\n"
    "DTSTART;TZID=Europe/Warsaw:20270105T100000\r\nDTEND;TZID=Europe/Warsaw:20270105T110000\r\n"
    "URL:https://example.test/meeting\r\nATTENDEE:mailto:private@example.test\r\n"
    "BEGIN:VALARM\r\nACTION:EMAIL\r\nTRIGGER:-PT5M\r\nEND:VALARM\r\nEND:VEVENT\r\n"
    "BEGIN:VEVENT\r\nUID:all-day@example.test\r\nSUMMARY:Free day\r\nDTSTART;VALUE=DATE:20270106\r\n"
    "DTEND;VALUE=DATE:20270109\r\nEND:VEVENT\r\n");
bool put(const QString &path, const QByteArray &bytes)
{
    QFile f(path);
    return f.open(QIODevice::WriteOnly | QIODevice::Truncate) && f.write(bytes) == bytes.size();
}
}
void PlannerIcsTest::timedAndAllDay()
{
    const auto parsed = PlannerIcs::parse(fixture);
    QCOMPARE(parsed.error, QString());
    QCOMPARE(parsed.skipped, 0);
    QCOMPARE(parsed.events.size(), 2);
    const auto timed = parsed.events.first().toMap();
    QCOMPARE(timed.value("title").toString(), QString("Lab, reviewcontinuation"));
    QCOMPARE(timed.value("at").toLongLong(), QDateTime(QDate(2027, 1, 5), QTime(9, 0), QTimeZone::UTC).toMSecsSinceEpoch());
    QCOMPARE(timed.value("endsAt").toLongLong() - timed.value("at").toLongLong(), qint64(3600000));
    QCOMPARE(timed.value("link").toString(), QString("https://example.test/meeting"));
    QVERIFY(!timed.contains("attendee"));
    QVERIFY(!timed.contains("alarm"));
    QVERIFY(!timed.contains("uid"));
    const auto all = parsed.events.last().toMap();
    QVERIFY(all.value("allDay").toBool());
    QCOMPARE(all.value("date").toString(), QString("2027-01-06"));
    QCOMPARE(all.value("endDate").toString(), QString("2027-01-09"));
    QVERIFY(!all.contains("at"));
    QCOMPARE(all.value("time").toString(), QString());
}
void PlannerIcsTest::skippedEvents()
{
    QByteArray body;
    const auto add = [&body](QByteArray uid, QByteArray date, QByteArray extras = {}) {
        body += "BEGIN:VEVENT\r\nUID:" + uid + "\r\nSUMMARY:Example\r\n" + date + "\r\n" + extras + "END:VEVENT\r\n";
    };
    add("recurring", "DTSTART:20270101T090000Z", "RRULE:FREQ=DAILY\r\n");
    add("unknown-zone", "DTSTART;TZID=Invalid/Zone:20270101T090000");
    add("ambiguous", "DTSTART;TZID=Europe/Warsaw:20271031T023000");
    add("cancelled", "DTSTART:20270101T090000Z", "STATUS:CANCELLED\r\n");
    add("duplicate", "DTSTART:20270101T090000Z", "URL:javascript:alert(1)\r\n");
    add("duplicate", "DTSTART:20270101T090000Z");
    const auto parsed = PlannerIcs::parse(calendar(body));
    QCOMPARE(parsed.error, QString());
    QCOMPARE(parsed.skipped, 5);
    QCOMPARE(parsed.events.size(), 1);
    QVERIFY(!parsed.events.first().toMap().contains("link"));
}
void PlannerIcsTest::invalidFiles()
{
    QVERIFY(!PlannerIcs::parse("BEGIN:VCALENDAR\nEND:VCALENDAR\n").error.isEmpty());
    QVERIFY(!PlannerIcs::parse("BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nEND:VCALENDAR\n").error.isEmpty());
    QVERIFY(!PlannerIcs::parse(fixture + "ATTACH:file:///private").error.isEmpty());
    QVERIFY(!PlannerIcs::parse(QByteArray(1024*1024+1, 'a')).error.isEmpty());
    QVERIFY(!PlannerIcs::readLocal(QUrl("https://example.test/calendar.ics")).error.isEmpty());
    QTemporaryDir dir;
    QVERIFY(put(dir.filePath("file.txt"), fixture));
    QVERIFY(!PlannerIcs::readLocal(QUrl::fromLocalFile(dir.filePath("file.txt"))).error.isEmpty());
}
void PlannerIcsTest::explicitImport()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, dir.path());
    QCoreApplication::setOrganizationName("PrizmaIcsTest");
    QCoreApplication::setApplicationName("Calendar");
    Planner planner;
    QVERIFY(planner.addEvent("2027-01-05", "10:00", "Personal"));
    const auto file = dir.filePath("sample.ics");
    QVERIFY(put(file, fixture));
    auto preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(preview.value("count").toInt(), 2);
    QCOMPARE(planner.events().size(), 1);
    QCOMPARE(planner.confirmIcs("not-the-token"), -1);
    auto token = preview.value("token").toString();
    planner.cancelIcs(token);
    QCOMPARE(planner.confirmIcs(token), -1);
    preview = planner.previewIcs(QUrl::fromLocalFile(file));
    token = preview.value("token").toString();
    // Confirmation applies exactly the reviewed snapshot, not a changed file.
    QVERIFY(put(file, "bad"));
    QCOMPARE(planner.confirmIcs(token), 2);
    QCOMPARE(planner.confirmIcs(token), -1);
    QCOMPARE(planner.events().size(), 3);
    QVERIFY(put(file, fixture));
    preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(preview.value("duplicates").toInt(), 2);
    QCOMPARE(preview.value("count").toInt(), 0);
    QCOMPARE(preview.value("token").toString(), QString());
    Planner reopened;
    QCOMPARE(reopened.events().size(), 3);
}
void PlannerIcsTest::sourceClassificationDoesNotModifyRecords()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, dir.path());
    QCoreApplication::setOrganizationName("PrizmaIcsTest");
    QCoreApplication::setApplicationName("Sources");
    Planner planner;
    QVERIFY(planner.addEvent("2027-01-05", "10:00", "Personal"));
    const auto file = dir.filePath("private-calendar-name.ics");
    QVERIFY(put(file, fixture));
    const auto preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(planner.confirmIcs(preview.value("token").toString()), 2);
    QSettings settings;
    settings.sync();
    const auto keys = settings.allKeys();
    QMap<QString, QVariant> before;
    for (const auto &key : keys) before.insert(key, settings.value(key));
    auto classified = planner.events();
    int imported = 0, local = 0;
    for (const auto &row : classified) {
        const auto event = row.toMap();
        if (event.value("sourceKind").toString() == u"ics") ++imported;
        if (event.value("sourceKind").toString() == u"local") ++local;
        QVERIFY(!event.value("sourceKind").toString().contains("private-calendar-name"));
    }
    QCOMPARE(imported, 2);
    QCOMPARE(local, 1);
    settings.sync();
    QCOMPARE(settings.allKeys(), keys);
    for (const auto &key : keys) QCOMPARE(settings.value(key), before.value(key));
    Planner reopened;
    QCOMPARE(reopened.events(), classified);
    auto again = reopened.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(again.value("duplicates").toInt(), 2);
    QCOMPARE(again.value("count").toInt(), 0);
}

void PlannerIcsTest::optionalManualTimedEvent()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, dir.path());
    QCoreApplication::setOrganizationName("PrizmaIcsTest");
    QCoreApplication::setApplicationName("LocalDuration");
    Planner planner;
    QVERIFY(planner.addEvent("2027-01-05", "10:00", "Legacy point"));
    const auto old = planner.events().first().toMap();
    QVERIFY(!old.contains("at") && !old.contains("endsAt"));
    QCOMPARE(planner.timedEventTimeError("2027-01-05", "09:00", "10:30"), QString());
    QVERIFY(planner.addTimedEvent("2027-01-05", "09:00", "10:30", "Exact timed event", "https://example.test/meeting"));
    QCOMPARE(planner.events().size(), 2);
    const auto timed = planner.events().first().toMap();
    QCOMPARE(timed.value("title").toString(), QString("Exact timed event"));
    QCOMPARE(timed.value("sourceKind").toString(), QString("local"));
    QCOMPARE(timed.value("at").toLongLong(), QDateTime(QDate(2027,1,5), QTime(9,0), QTimeZone::LocalTime, QDateTime::TransitionResolution::Reject).toMSecsSinceEpoch());
    QCOMPARE(timed.value("date"), QVariant("2027-01-05"));
    QCOMPARE(timed.value("time"), QVariant("09:00"));
    QCOMPARE(timed.value("endsAt").toLongLong()-timed.value("at").toLongLong(), qint64(90*60000));
    QVERIFY(!timed.contains("icsKey") && !timed.contains("kind") && !timed.value("allDay").toBool());
    QCOMPARE(planner.events().last().toMap(), old);
    const auto saved = planner.events();
    for (const QString &end : {QString(),QStringLiteral("09:00"),QStringLiteral("08:59"),QStringLiteral("24:00"),QStringLiteral("9:30")})
        QVERIFY(!planner.addTimedEvent("2027-01-05", "09:00", end, "Rejected", ""));
    QVERIFY(!planner.addTimedEvent("2027-01-05", "09:00", "09:30", "Rejected", "javascript:alert(1)"));
    QCOMPARE(planner.events(),saved);
    Planner reopened;
    QCOMPARE(reopened.events(),saved);
}

void PlannerIcsTest::manualTimeRejectsAmbiguousAndMissingWallTimes()
{
    const QTimeZone warsaw(QByteArrayLiteral("Europe/Warsaw"));
    QVERIFY(warsaw.isValid());
    using PlannerLocalTime::sameDay;
    QCOMPARE(sameDay("2027-03-28", "02:30", "03:30", warsaw).error, QString("zone"));
    QCOMPARE(sameDay("2027-03-28", "01:30", "02:30", warsaw).error, QString("zone"));
    QCOMPARE(sameDay("2027-10-31", "02:30", "03:30", warsaw).error, QString("zone"));
    QCOMPARE(sameDay("2027-10-31", "01:30", "02:30", warsaw).error, QString("zone"));
    const auto spring = sameDay("2027-03-28", "01:30", "03:30", warsaw);
    QCOMPARE(spring.error, QString());
    QCOMPARE(spring.endsAt-spring.at,qint64(3600000));
    const auto fall = sameDay("2027-10-31", "01:30", "03:30", warsaw);
    QCOMPARE(fall.error, QString());
    QCOMPARE(fall.endsAt-fall.at,qint64(3*3600000));
    QCOMPARE(sameDay("2027-01-05", "23:30", "00:30", warsaw).error, QString("order"));
    QCOMPARE(sameDay("2027-02-30", "09:00", "10:00", warsaw).error, QString("format"));
    QCOMPARE(sameDay("2027-01-05", "09:00", "09:00", warsaw).error, QString("order"));
}

namespace {
const QByteArray recurring = calendar(
    "BEGIN:VEVENT\r\nUID:weekly@example.test\r\nSUMMARY:Weekly study\r\n"
    "DTSTART;TZID=Europe/Warsaw:20270322T100000\r\nDTEND;TZID=Europe/Warsaw:20270322T110000\r\n"
    "RRULE:FREQ=WEEKLY;BYDAY=MO,WE;COUNT=5\r\nEXDATE;TZID=Europe/Warsaw:20270324T100000\r\n"
    "EXDATE:20270331T080000Z\r\nEND:VEVENT\r\n"
    "BEGIN:VEVENT\r\nUID:daily@example.test\r\nSUMMARY:Daily study\r\n"
    "DTSTART;VALUE=DATE:20270101\r\nDTEND;VALUE=DATE:20270103\r\n"
    "RRULE:FREQ=DAILY;INTERVAL=2;UNTIL=20270105\r\nEND:VEVENT\r\n");
QByteArray meeting(const QByteArray &uid, const QByteArray &extra, const QByteArray &date = "DTSTART:20270101T090000Z")
{
    return "BEGIN:VEVENT\r\nUID:" + uid + "\r\nSUMMARY:Fixture\r\n" + date + "\r\n" + extra + "END:VEVENT\r\n";
}
}
void PlannerIcsTest::finiteRecurrence()
{
    const auto parsed = PlannerIcs::parse(recurring);
    QVERIFY(parsed.error.isEmpty());
    QCOMPARE(parsed.skipped, 0);
    QCOMPARE(parsed.events.size(), 6);
    for (int i = 0; i < 3; ++i) {
        const auto row = parsed.events.at(i).toMap();
        const auto day = QDate(2027, 3, 22).addDays(7*i);
        QCOMPARE(row.value("at").toLongLong(), QDateTime(day, QTime(i ? 8 : 9, 0), QTimeZone::UTC).toMSecsSinceEpoch());
        QCOMPARE(row.value("endsAt").toLongLong() - row.value("at").toLongLong(), qint64(3600000));
    }
    for (int i = 0; i < 3; ++i) {
        const auto row = parsed.events.at(i + 3).toMap();
        QCOMPARE(row.value("date").toString(), QDate(2027, 1, 1).addDays(2*i).toString(Qt::ISODate));
        QCOMPARE(row.value("endDate").toString(), QDate(2027, 1, 3).addDays(2*i).toString(Qt::ISODate));
    }
    const auto until = PlannerIcs::parse(calendar(meeting("timed", "RRULE:FREQ=DAILY;UNTIL=20270103T080000Z\r\n", "DTSTART;TZID=Europe/Warsaw:20270101T090000")));
    QCOMPARE(until.events.size(), 3);
}
void PlannerIcsTest::recurrenceSafety()
{
    QByteArray body;
    body += meeting("infinite", "RRULE:FREQ=DAILY\r\n");
    body += meeting("unsupported", "RRULE:FREQ=MONTHLY;COUNT=2\r\n");
    body += meeting("too-many", "RRULE:FREQ=DAILY;COUNT=501\r\n");
    body += meeting("too-far", "RRULE:FREQ=WEEKLY;INTERVAL=366;COUNT=2\r\n");
    body += meeting("overridden", "RRULE:FREQ=DAILY;COUNT=3\r\n");
    body += meeting("overridden", "RECURRENCE-ID;RANGE=THISANDFUTURE:20270102T090000Z\r\nSTATUS:CANCELLED\r\n");
    body += meeting("gap", "RRULE:FREQ=DAILY;COUNT=3\r\n", "DTSTART;TZID=Europe/Warsaw:20270327T023000");
    body += meeting("bad-ex", "RRULE:FREQ=DAILY;COUNT=2\r\nEXDATE;TZID=Invalid/Zone:20270102T090000\r\n");
    body += meeting("good", "");
    const auto parsed = PlannerIcs::parse(calendar(body));
    QCOMPARE(parsed.skipped, 8);
    QCOMPARE(parsed.events.size(), 1);
    QVERIFY(PlannerIcs::parse(calendar(meeting("a", "RRULE:FREQ=DAILY;COUNT=500\r\n") + meeting("b", ""))).error == "size");
}
void PlannerIcsTest::recurrenceDeduplication()
{
    QTemporaryDir dir;
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, dir.path());
    Planner planner;
    const auto file = dir.filePath("series.ics");
    QVERIFY(put(file, recurring));
    auto preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(preview.value("count").toInt(), 6);
    QCOMPARE(planner.confirmIcs(preview.value("token").toString()), 6);
    preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(preview.value("duplicates").toInt(), 6);
    QCOMPARE(preview.value("count").toInt(), 0);
}
namespace {
QByteArray detached(const QByteArray &uid, const QByteArray &reference, const QByteArray &extra)
{
    return "BEGIN:VEVENT\r\nUID:" + uid + "\r\n" + reference + "\r\n" + extra + "END:VEVENT\r\n";
}
QByteArray timedMaster()
{
    return "BEGIN:VEVENT\r\nUID:series\r\nSUMMARY:Morning seminar\r\n"
        "DTSTART;TZID=Europe/Warsaw:20270322T100000\r\nDTEND;TZID=Europe/Warsaw:20270322T110000\r\n"
        "RRULE:FREQ=WEEKLY;BYDAY=MO,WE;COUNT=5\r\nEND:VEVENT\r\n";
}
qint64 instant(const QDate &date, const QTime &time)
{
    return QDateTime(date, time, QTimeZone::UTC).toMSecsSinceEpoch();
}
}

void PlannerIcsTest::detachedTimedExceptions()
{
    const auto base = PlannerIcs::parse(calendar(timedMaster()));
    QCOMPARE(base.events.size(), 5);
    // Detached exceptions can precede their master; canceled VEVENTs need only
    // a trustworthy UID and recurrence identifier, not a fabricated title/start.
    const auto cancel = detached("series", "RECURRENCE-ID;TZID=Europe/Warsaw:20270324T100000",
                                  "STATUS:CANCELLED\r\n");
    const auto move = detached("series", "RECURRENCE-ID;TZID=Europe/Warsaw:20270331T100000",
        "SUMMARY:Rescheduled seminar\r\nDTSTART;TZID=Europe/Warsaw:20270401T140000\r\n"
        "DTEND;TZID=Europe/Warsaw:20270401T153000\r\nURL:https://example.test/new\r\n"
        "ATTENDEE:mailto:secret@example.test\r\nSTATUS:CONFIRMED\r\n");
    const auto parsed = PlannerIcs::parse(calendar(cancel + timedMaster() + move));
    QCOMPARE(parsed.error, QString());
    QCOMPARE(parsed.skipped, 0);
    QCOMPARE(parsed.events.size(), 4);
    QCOMPARE(parsed.events.at(0).toMap().value("at").toLongLong(), instant(QDate(2027,3,22),QTime(9,0)));
    QCOMPARE(parsed.events.at(1).toMap().value("at").toLongLong(), instant(QDate(2027,3,29),QTime(8,0)));
    const auto replaced = parsed.events.at(2).toMap();
    QCOMPARE(replaced.value("title").toString(), QString("Rescheduled seminar"));
    QCOMPARE(replaced.value("at").toLongLong(), instant(QDate(2027,4,1),QTime(12,0)));
    QCOMPARE(replaced.value("endsAt").toLongLong()-replaced.value("at").toLongLong(), qint64(90*60000));
    QCOMPARE(replaced.value("link").toString(), QString("https://example.test/new"));
    QCOMPARE(replaced.value("icsKey"), base.events.at(3).toMap().value("icsKey"));
    QVERIFY(!replaced.contains("attendee") && !replaced.contains("uid") && !replaced.contains("recurrenceId"));
    QCOMPARE(parsed.events.at(3).toMap().value("at").toLongLong(), instant(QDate(2027,4,5),QTime(8,0)));
}

void PlannerIcsTest::detachedAllDayAndFloating()
{
    const auto all = "BEGIN:VEVENT\r\nUID:day\r\nSUMMARY:Study days\r\nDTSTART;VALUE=DATE:20270101\r\n"
        "DTEND;VALUE=DATE:20270103\r\nRRULE:FREQ=DAILY;COUNT=3\r\nEND:VEVENT\r\n";
    const auto parsed = PlannerIcs::parse(calendar(all
        + detached("day", "RECURRENCE-ID;VALUE=DATE:20270102", "STATUS:CANCELLED\r\n")
        + detached("day", "RECURRENCE-ID;VALUE=DATE:20270101", "SUMMARY:Moved day\r\n"
            "DTSTART;VALUE=DATE:20270110\r\nDTEND;VALUE=DATE:20270111\r\n")));
    QCOMPARE(parsed.skipped, 0);
    QCOMPARE(parsed.events.size(), 2);
    QCOMPARE(parsed.events.first().toMap().value("date"), QVariant("2027-01-10"));
    QCOMPARE(parsed.events.first().toMap().value("endDate"), QVariant("2027-01-11"));
    QCOMPARE(parsed.events.first().toMap().value("icsKey"), PlannerIcs::parse(calendar(all)).events.first().toMap().value("icsKey"));
    QVERIFY(parsed.events.first().toMap().value("allDay").toBool());
    QVERIFY(!parsed.events.first().toMap().contains("at"));
    const auto floating = meeting("floating", "RRULE:FREQ=DAILY;COUNT=2\r\n", "DTSTART:20270101T090000");
    const auto floatingParsed = PlannerIcs::parse(calendar(floating
        + detached("floating", "RECURRENCE-ID:20270102T090000", "SUMMARY:Later local\r\nDTSTART:20270102T120000\r\n")));
    QCOMPARE(floatingParsed.events.size(), 2);
    QCOMPARE(floatingParsed.events.last().toMap().value("time"), QVariant("12:00"));
    const auto redundant = PlannerIcs::parse(calendar(meeting("redundant", "RRULE:FREQ=DAILY;COUNT=2\r\nEXDATE:20270102T090000Z\r\n")
        + detached("redundant", "RECURRENCE-ID:20270102T090000Z", "STATUS:CANCELLED\r\n")));
    QCOMPARE(redundant.skipped, 0);
    QCOMPARE(redundant.events.size(), 1);
    const auto allCancelled = PlannerIcs::parse(calendar(meeting("all-cancel", "RRULE:FREQ=DAILY;COUNT=1\r\n")
        + detached("all-cancel", "RECURRENCE-ID:20270101T090000Z", "STATUS:CANCELLED\r\n")));
    QCOMPARE(allCancelled.skipped, 0);
    QVERIFY(allCancelled.events.isEmpty());
    const auto until = PlannerIcs::parse(calendar(meeting("until", "RRULE:FREQ=DAILY;UNTIL=20270103T090000Z\r\n")
        + detached("until", "RECURRENCE-ID:20270103T090000Z", "STATUS:CANCELLED\r\n")));
    QCOMPARE(until.skipped, 0);
    QCOMPARE(until.events.size(), 2);
    const auto cap = PlannerIcs::parse(calendar(meeting("cap", "RRULE:FREQ=DAILY;COUNT=500\r\n")
        + detached("cap", "RECURRENCE-ID:20270101T090000Z", "STATUS:CANCELLED\r\n") + meeting("single","")));
    QCOMPARE(cap.error, QString());
    QCOMPARE(cap.events.size(),500);
}

void PlannerIcsTest::floatingLocalRoundTrip()
{
    // A floating wall time is local time, not an inferred named time zone.
    // The CTest POSIX-TZ fixture exercises a backend that disagrees with libc
    // about a seconds-resolution offset; ordinary UTC/IANA zones also run it.
    const QByteArray body = "BEGIN:VEVENT\r\nUID:floating-duration\r\nSUMMARY:Local appointment\r\n"
        "DTSTART:20270101T091534\r\nDTEND:20270101T101534\r\nRRULE:FREQ=DAILY;COUNT=3\r\nEND:VEVENT\r\n";
    const auto parsed = PlannerIcs::parse(calendar(body));
    QCOMPARE(parsed.skipped, 0);
    QCOMPARE(parsed.events.size(), 3);
    for (int i = 0; i < 3; ++i) {
        const auto record = parsed.events.at(i).toMap();
        const QDate day = QDate(2027,1,1).addDays(i);
        const auto at = record.value("at").toLongLong();
        const auto local = QDateTime::fromMSecsSinceEpoch(at);
        QCOMPARE(local.date(), day);
        QCOMPARE(local.time(), QTime(9,15,34));
        QCOMPARE(record.value("date").toString(), day.toString(Qt::ISODate));
        QCOMPARE(record.value("time"), QVariant("09:15"));
        QCOMPARE(record.value("endsAt").toLongLong()-at, qint64(3600000));
    }
    // The explicit DST CTest fixture uses the same platform-local conversion
    // to make sure the ambiguous and missing times are still rejected.
    if (qgetenv("TZ") == "Europe/Warsaw") {
        const auto rejected = PlannerIcs::parse(calendar(
            meeting("floating-gap", "", "DTSTART:20270328T023000")
            + meeting("floating-fold", "", "DTSTART:20271031T023000")));
        QCOMPARE(rejected.skipped, 2);
        QVERIFY(rejected.events.isEmpty());
        QCOMPARE(PlannerLocalTime::sameDay("2027-03-28", "02:30", "03:30", QTimeZone::LocalTime).error, QString("zone"));
        QCOMPARE(PlannerLocalTime::sameDay("2027-10-31", "02:30", "03:30", QTimeZone::LocalTime).error, QString("zone"));
    }
}

void PlannerIcsTest::detachedExceptionSafety()
{
    const auto master = [](const QByteArray &uid) { return meeting(uid,"RRULE:FREQ=DAILY;COUNT=2\r\n"); };
    const auto cancellation = [](const QByteArray &uid, const QByteArray &rid) { return detached(uid,rid,"STATUS:CANCELLED\r\n"); };
    const QByteArray rid = "RECURRENCE-ID:20270102T090000Z";
    const auto rejects = [&](const QByteArray &body, int skipped) {
        const auto parsed = PlannerIcs::parse(calendar(body + meeting("unrelated","")));
        QCOMPARE(parsed.error, QString());
        QCOMPARE(parsed.skipped, skipped);
        QCOMPARE(parsed.events.size(), 1);
        QCOMPARE(parsed.events.first().toMap().value("title").toString(), QString("Fixture"));
    };
    rejects(cancellation("orphan",rid),1);
    rejects(master("unmatched") + cancellation("unmatched","RECURRENCE-ID:20270103T090000Z"),2);
    rejects(master("duplicates") + cancellation("duplicates",rid) + cancellation("duplicates",rid),3);
    rejects(master("double-master") + master("double-master") + cancellation("double-master",rid),3);
    rejects(master("range") + cancellation("range","RECURRENCE-ID;RANGE=THISANDFUTURE:20270102T090000Z"),2);
    rejects(master("wrong-type") + cancellation("wrong-type","RECURRENCE-ID;VALUE=DATE:20270102"),2);
    rejects(master("bad-zone") + cancellation("bad-zone","RECURRENCE-ID;TZID=Invalid/Zone:20270102T090000"),2);
    rejects(meeting("floating", "RRULE:FREQ=DAILY;COUNT=2\r\n", "DTSTART:20270101T090000") + cancellation("floating",rid),2);
    rejects(timedMaster() + cancellation("series","RECURRENCE-ID:20270324T090000Z"),2);
    rejects(master("no-summary") + detached("no-summary",rid,"DTSTART:20270102T120000Z\r\n"),2);
    rejects(master("unknown-status") + detached("unknown-status",rid,
        "SUMMARY:Moved\r\nDTSTART:20270102T120000Z\r\nSTATUS:UNKNOWN\r\n"),2);
    rejects(timedMaster() + detached("series","RECURRENCE-ID;TZID=Europe/Warsaw:20270324T100000",
        "SUMMARY:No end\r\nDTSTART;TZID=Europe/Warsaw:20270324T120000\r\n"),2);
    rejects(meeting("excluded","RRULE:FREQ=DAILY;COUNT=2\r\nEXDATE:20270102T090000Z\r\n")
        + detached("excluded",rid,"SUMMARY:Conflict\r\nDTSTART:20270102T120000Z\r\n"),2);
    rejects(master("malformed") + detached("malformed",rid,"STATUS:CANCELLED\r\nRECURRENCE-ID:20270101T090000Z\r\n"),2);
    rejects(timedMaster() + detached("series","RECURRENCE-ID;TZID=Europe/Warsaw:20270324T100000",
        "SUMMARY:DST gap\r\nDTSTART;TZID=Europe/Warsaw:20270328T023000\r\nDTEND;TZID=Europe/Warsaw:20270328T033000\r\n"),2);
    // Untrustworthy UIDs prevent safe group attribution, so reject the file
    // rather than accidentally resurrecting an exception's unknown master.
    const QByteArray missingUid = "BEGIN:VEVENT\r\nRECURRENCE-ID:20270102T090000Z\r\nSTATUS:CANCELLED\r\nEND:VEVENT\r\n";
    QCOMPARE(PlannerIcs::parse(calendar(master("maybe")+missingUid)).error,QString("format"));
    QCOMPARE(PlannerIcs::parse(calendar(master("a")+master("b")
        + detached("a",rid,"UID:b\r\nSTATUS:CANCELLED\r\n"))).error,QString("format"));
    auto methodCancel = calendar(master("scheduling")+cancellation("scheduling",rid));
    methodCancel.replace("VERSION:2.0\r\n","VERSION:2.0\r\nMETHOD:CANCEL\r\n");
    QCOMPARE(PlannerIcs::parse(methodCancel).error,QString("format"));
}

void PlannerIcsTest::detachedImportRemainsAddOnly()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat,QSettings::UserScope,dir.path());
    Planner planner;
    const auto file = dir.filePath("exceptions.ics");
    const auto master = meeting("update","RRULE:FREQ=DAILY;COUNT=3\r\n");
    const auto canceled = detached("update","RECURRENCE-ID:20270102T090000Z","STATUS:CANCELLED\r\n");
    const auto moved = detached("update","RECURRENCE-ID:20270103T090000Z","SUMMARY:Moved\r\nDTSTART:20270104T120000Z\r\n");
    QVERIFY(put(file,calendar(master)));
    auto preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(preview.value("count").toInt(),3);
    QCOMPARE(planner.confirmIcs(preview.value("token").toString()),3);
    const auto original = planner.events();
    QVERIFY(put(file,calendar(master+canceled+moved)));
    preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(preview.value("count").toInt(),0);
    QCOMPARE(preview.value("duplicates").toInt(),2);
    QCOMPARE(preview.value("token").toString(),QString());
    QCOMPARE(planner.events(),original);
    // An initial import of the same snapshot has the actual final occurrence
    // set, with preview/cancel keeping the local calendar unchanged.
    const auto secondFile = dir.filePath("fresh.ics");
    QByteArray fresh = calendar(master+canceled+moved);
    fresh.replace("UID:update", "UID:fresh");
    QVERIFY(put(secondFile,fresh));
    preview = planner.previewIcs(QUrl::fromLocalFile(secondFile));
    QCOMPARE(preview.value("count").toInt(),2);
    QCOMPARE(planner.events(),original);
    planner.cancelIcs(preview.value("token").toString());
    QCOMPARE(planner.events(),original);
    preview = planner.previewIcs(QUrl::fromLocalFile(secondFile));
    QCOMPARE(planner.confirmIcs(preview.value("token").toString()),2);
    QCOMPARE(planner.events().size(),5);
}
QTEST_GUILESS_MAIN(PlannerIcsTest)
#include "planner_ics_test.moc"
