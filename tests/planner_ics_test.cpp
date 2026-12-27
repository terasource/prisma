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
QTEST_GUILESS_MAIN(PlannerIcsTest)
#include "planner_ics_test.moc"
