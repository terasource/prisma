#include "planner.h"
#include "planner_ics.h"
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
    void finiteRecurrence();
    void recurrenceSafety();
    void recurrenceDeduplication();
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
    body += meeting("overridden", "RECURRENCE-ID:20270102T090000Z\r\nSTATUS:CANCELLED\r\n");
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
QTEST_GUILESS_MAIN(PlannerIcsTest)
#include "planner_ics_test.moc"
