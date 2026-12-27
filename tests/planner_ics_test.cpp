#include "planner.h"
#include "planner_ics.h"
#include "planner_local_time.h"
#include <QDateTime>
#include <QFile>
#include <QSettings>
#include <QSignalSpy>
#include <QSet>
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
    void labeledImportSnapshotAndGlobalDedupe();
    void labeledImportValidationAndCapacity();
    void optionalManualTimedEvent();
    void localEventEditExactIdentityAndValidation();
    void localEventEditRejectsStaleAndImported();
    void manualTimeRejectsAmbiguousAndMissingWallTimes();
    void finiteRecurrence();
    void monthlyFiniteRecurrence();
    void monthlyDetachedAndExclusions();
    void monthlySafety();
    void yearlyFiniteRecurrence();
    void yearlyDetachedAndExclusions();
    void yearlySafety();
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

void PlannerIcsTest::labeledImportSnapshotAndGlobalDedupe()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, dir.path());
    QCoreApplication::setOrganizationName("PrizmaIcsTest");
    QCoreApplication::setApplicationName("CalendarLabels");
    Planner planner;
    QVERIFY(planner.addEvent("2027-01-05", "08:00", "Local record"));
    const auto file = dir.filePath("private-calendar-name.ics");
    QVERIFY(put(file, fixture));
    auto preview = planner.previewLabeledIcs(QUrl::fromLocalFile(file), QStringLiteral("  Okul Çalışma  "));
    QCOMPARE(preview.value("error").toString(), QString());
    QCOMPARE(preview.value("calendarLabel").toString(), QStringLiteral("Okul Çalışma"));
    QCOMPARE(preview.value("count").toInt(), 2);
    QCOMPARE(planner.events().size(), 1);
    QVERIFY(put(file, "changed file"));
    QCOMPARE(planner.confirmIcs(preview.value("token").toString()), 2);
    const auto original = planner.events();
    int labeled = 0;
    for (const auto &row : original) {
        const auto record = row.toMap();
        if (record.value("sourceKind") == QVariant("ics")) {
            QCOMPARE(record.value("calendarLabel").toString(), QStringLiteral("Okul Çalışma"));
            ++labeled;
        } else QVERIFY(!record.contains("calendarLabel"));
        QVERIFY(!record.values().contains(QVariant(file)));
    }
    QCOMPARE(labeled, 2);
    // Same UID stays a duplicate regardless of label, and never retags the
    // existing occurrence. A new UID in the same import gets the new label.
    auto mixed = fixture;
    mixed.replace("END:VCALENDAR\r\n", "BEGIN:VEVENT\r\nUID:new-label-event\r\nSUMMARY:Other\r\nDTSTART;VALUE=DATE:20270107\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n");
    QVERIFY(put(file, mixed));
    preview = planner.previewLabeledIcs(QUrl::fromLocalFile(file), "Work");
    QCOMPARE(preview.value("duplicates").toInt(), 2);
    QCOMPARE(preview.value("count").toInt(), 1);
    QCOMPARE(planner.confirmIcs(preview.value("token").toString()), 1);
    for (const auto &row : original) QVERIFY(planner.events().contains(row));
    QCOMPARE(planner.events().size(), 4);
    for (const auto &row : planner.events()) {
        const auto event = row.toMap();
        if (event.value("title") == QVariant("Other")) QCOMPARE(event.value("calendarLabel"), QVariant("Work"));
    }
    auto legacy = fixture;
    legacy.replace("timed@example.test", "different-timed");
    legacy.replace("all-day@example.test", "different-all-day");
    QVERIFY(put(file, legacy));
    preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(planner.confirmIcs(preview.value("token").toString()), 2);
    int unlabelled = 0;
    for (const auto &row : planner.events()) {
        const auto event = row.toMap();
        if (event.value("sourceKind") == QVariant("ics") && !event.contains("calendarLabel")) ++unlabelled;
    }
    QCOMPARE(unlabelled, 2);
    Planner reopened;
    QCOMPARE(reopened.events(), planner.events());
    // Stored malformed optional data is masked on read, never repaired or
    // interpreted as a provider/path; labels are meaningful only on ICS rows.
    QSettings settings;
    for (const auto &key : settings.allKeys()) {
        auto event = settings.value(key).toMap();
        if (event.value("title") == QVariant("Local record") || event.value("title") == QVariant("Other")) {
            event.insert("calendarLabel", "file:///private/calendar.ics");
            settings.setValue(key, event);
        }
    }
    settings.sync();
    Planner malformed;
    for (const auto &row : malformed.events()) {
        const auto event = row.toMap();
        if (event.value("title") == QVariant("Local record") || event.value("title") == QVariant("Other"))
            QVERIFY(!event.contains("calendarLabel"));
    }
    for (const auto &key : settings.allKeys()) {
        auto event = settings.value(key).toMap();
        if (event.value("title") == QVariant("Local record") || event.value("title") == QVariant("Other"))
            QCOMPARE(event.value("calendarLabel"), QVariant("file:///private/calendar.ics"));
    }
}

void PlannerIcsTest::labeledImportValidationAndCapacity()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, dir.path());
    QCoreApplication::setOrganizationName("PrizmaIcsTest");
    QCoreApplication::setApplicationName("CalendarLabelBounds");
    Planner planner;
    const auto file = dir.filePath("selected.ics");
    QVERIFY(put(file, fixture));
    const auto pending = planner.previewLabeledIcs(QUrl::fromLocalFile(file), "Pending");
    QVERIFY(!pending.value("token").toString().isEmpty());
    for (const auto &invalid : {QString("/secret/name"), QString("https://provider.test"), QString("archive.ics"),
            QString("Label\nNext"), QString("Label\tNext"), QString(41, u'a'), QStringLiteral("Etiket\u202E"), QString("---")}) {
        const auto rejected = planner.previewLabeledIcs(QUrl::fromLocalFile(file), invalid);
        QCOMPARE(rejected.value("error"), QVariant("label"));
        QVERIFY(rejected.value("token").toString().isEmpty());
    }
    QCOMPARE(planner.confirmIcs(pending.value("token").toString()), -1);
    QCOMPARE(planner.events().size(), 0);
    // Only distinct explicit labels count: at most 32 selectable groups.
    for (int i = 0; i < 32; ++i) {
        const QByteArray body = "BEGIN:VEVENT\r\nUID:label-" + QByteArray::number(i)
            + "\r\nSUMMARY:Bound\r\nDTSTART;VALUE=DATE:20270101\r\nEND:VEVENT\r\n";
        QVERIFY(put(file, calendar(body)));
        if (i == 31) {
            const auto competingFile = dir.filePath("competing.ics");
            QVERIFY(put(competingFile, calendar("BEGIN:VEVENT\r\nUID:competing-label\r\nSUMMARY:Competing\r\nDTSTART;VALUE=DATE:20270101\r\nEND:VEVENT\r\n")));
            const auto reviewed = planner.previewLabeledIcs(QUrl::fromLocalFile(competingFile), "Pending label");
            QCOMPARE(reviewed.value("count").toInt(), 1);
            Planner other;
            const auto last = other.previewLabeledIcs(QUrl::fromLocalFile(file), QString("Label %1").arg(i));
            QCOMPARE(other.confirmIcs(last.value("token").toString()), 1);
            // The capacity changed after review; no partial records are saved.
            QCOMPARE(planner.confirmIcs(reviewed.value("token").toString()), -1);
        } else {
            const auto preview = planner.previewLabeledIcs(QUrl::fromLocalFile(file), QString("Label %1").arg(i));
            QCOMPARE(preview.value("count").toInt(), 1);
            QCOMPARE(planner.confirmIcs(preview.value("token").toString()), 1);
        }
    }
    QCOMPARE(planner.events().size(), 32);
    const auto more = "BEGIN:VEVENT\r\nUID:extra-label\r\nSUMMARY:More\r\nDTSTART;VALUE=DATE:20270102\r\nEND:VEVENT\r\n";
    QVERIFY(put(file, calendar(more)));
    const auto overflow = planner.previewLabeledIcs(QUrl::fromLocalFile(file), "Too many");
    QCOMPARE(overflow.value("error"), QVariant("labels"));
    QCOMPARE(planner.events().size(), 32);
    const auto existing = planner.previewLabeledIcs(QUrl::fromLocalFile(file), "Label 1");
    QCOMPARE(planner.confirmIcs(existing.value("token").toString()), 1);
    QCOMPARE(planner.events().size(), 33);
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

void PlannerIcsTest::localEventEditExactIdentityAndValidation()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, dir.path());
    QCoreApplication::setOrganizationName("PrizmaIcsTest");
    QCoreApplication::setApplicationName("EventEdit");
    Planner planner;
    QSignalSpy changed(&planner, &Planner::eventsChanged);
    QVERIFY(planner.addEvent("2027-01-05", "10:00", "Legacy point", "https://example.test/old"));
    QVERIFY(planner.addTimedEvent("2027-01-06", "09:00", "10:30", "Timed event", ""));
    const auto pointId = planner.events().first().toMap().value("id").toString();
    const auto timedId = planner.events().last().toMap().value("id").toString();
    // Future/unknown fields are preserved, not reconstructed from UI values.
    QSettings settings;
    const auto pointKey = "planner/events/" + pointId;
    auto point = settings.value(pointKey).toMap();
    point.insert("futureMetadata", "keep");
    settings.setValue(pointKey, point);
    settings.sync();
    auto review = planner.reviewLocalEvent(pointId);
    auto token = review.value("token").toString();
    QVERIFY(!token.isEmpty());
    QCOMPARE(review.value("title"), QVariant("Legacy point"));
    QCOMPARE(review.value("timed"), QVariant(false));
    QCOMPARE(review.value("endTime"), QVariant(""));
    QVERIFY(!review.contains("futureMetadata"));
    QCOMPARE(planner.updateLocalEvent(token, "2027-02-30", "10:00", "", "No", ""), QString("format"));
    QCOMPARE(planner.updateLocalEvent(token, "2027-01-05", "10:00", "11:00", "No", ""), QString("type"));
    QCOMPARE(planner.updateLocalEvent(token, "2027-01-05", "10:00", "", "No", "javascript:alert(1)"), QString("link"));
    QCOMPARE(planner.updateLocalEvent(token, "2027-01-05", "10:00", "", "Bad\nTitle", ""), QString("title"));
    if (qgetenv("TZ") == "Europe/Warsaw") {
        QCOMPARE(planner.updateLocalEvent(token, "2027-03-28", "02:30", "", "Gap", ""), QString("zone"));
        QCOMPARE(planner.updateLocalEvent(token, "2027-10-31", "02:30", "", "Fold", ""), QString("zone"));
    }
    QCOMPARE(changed.count(), 2);
    QCOMPARE(planner.updateLocalEvent(token, "2027-01-07", "12:45", "", "Renamed point", ""), QString());
    QCOMPARE(changed.count(), 3);
    QCOMPARE(planner.updateLocalEvent(token, "2027-01-07", "12:45", "", "Again", ""), QString("stale"));
    QCOMPARE(planner.events().size(), 2);
    const auto edited = planner.events().last().toMap();
    QCOMPARE(edited.value("id"), QVariant(pointId));
    QCOMPARE(edited.value("title"), QVariant("Renamed point"));
    QCOMPARE(edited.value("date"), QVariant("2027-01-07"));
    QCOMPARE(edited.value("time"), QVariant("12:45"));
    QCOMPARE(edited.value("futureMetadata"), QVariant("keep"));
    QVERIFY(!edited.contains("link") && !edited.contains("at") && !edited.contains("endsAt") && !edited.contains("kind"));
    review = planner.reviewLocalEvent(timedId);
    token = review.value("token").toString();
    QVERIFY(!token.isEmpty());
    QCOMPARE(review.value("timed"), QVariant(true));
    QCOMPARE(review.value("endTime"), QVariant("10:30"));
    QCOMPARE(planner.updateLocalEvent(token, "2027-01-08", "10:00", "", "Timed", ""), QString("type"));
    QCOMPARE(planner.updateLocalEvent(token, "2027-01-08", "10:00", "09:00", "Timed", ""), QString("order"));
    if (qgetenv("TZ") == "Europe/Warsaw") {
        QCOMPARE(planner.updateLocalEvent(token, "2027-03-28", "02:30", "03:30", "Gap", ""), QString("zone"));
        QCOMPARE(planner.updateLocalEvent(token, "2027-10-31", "02:30", "03:30", "Fold", ""), QString("zone"));
    }
    QCOMPARE(planner.updateLocalEvent(token, "2027-01-08", "10:00", "11:45", "Moved timed", "example.test/meet"), QString());
    QCOMPARE(changed.count(), 4);
    const auto timed = planner.events().last().toMap();
    QCOMPARE(timed.value("id"), QVariant(timedId));
    QCOMPARE(timed.value("title"), QVariant("Moved timed"));
    QCOMPARE(timed.value("date"), QVariant("2027-01-08"));
    QCOMPARE(timed.value("time"), QVariant("10:00"));
    QCOMPARE(timed.value("link"), QVariant("https://example.test/meet"));
    QCOMPARE(timed.value("endsAt").toLongLong() - timed.value("at").toLongLong(), qint64(105*60000));
    const auto expected = PlannerLocalTime::sameDay("2027-01-08", "10:00", "11:45", QTimeZone::LocalTime);
    QCOMPARE(timed.value("at").toLongLong(), expected.at);
    review = planner.reviewLocalEvent(timedId);
    token = review.value("token").toString();
    QCOMPARE(planner.updateLocalEvent(token, "2027-01-08", "10:00", "11:45", "Title only", "example.test/meet"), QString());
    QCOMPARE(planner.events().last().toMap().value("at"), timed.value("at"));
    QCOMPARE(planner.events().last().toMap().value("endsAt"), timed.value("endsAt"));
    Planner reopened;
    QCOMPARE(reopened.events(), planner.events());
}

void PlannerIcsTest::localEventEditRejectsStaleAndImported()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, dir.path());
    QCoreApplication::setOrganizationName("PrizmaIcsTest");
    QCoreApplication::setApplicationName("EventEditStale");
    Planner planner;
    QVERIFY(planner.addEvent("2027-01-05", "10:00", "Point"));
    const auto id = planner.events().first().toMap().value("id").toString();
    const auto token = planner.reviewLocalEvent(id).value("token").toString();
    QVERIFY(!token.isEmpty());
    QSettings settings;
    const auto key = "planner/events/" + id;
    auto changed = settings.value(key).toMap();
    changed.insert("unknown", 42);
    settings.setValue(key, changed);
    settings.sync();
    QCOMPARE(planner.updateLocalEvent(token, "2027-01-05", "11:30", "", "Stale", ""), QString("stale"));
    QCOMPARE(settings.value(key).toMap(), changed);
    auto fresh = planner.reviewLocalEvent(id).value("token").toString();
    QVERIFY(!fresh.isEmpty());
    // Even QVariant-compatible number/string replacements are different
    // persisted values and must invalidate the reviewed record.
    changed.insert("unknown", QString("42"));
    settings.setValue(key,changed);
    settings.sync();
    QCOMPARE(planner.updateLocalEvent(fresh, "2027-01-05", "11:30", "", "Type changed", ""), QString("stale"));
    QCOMPARE(settings.value(key).toMap().value("unknown").metaType().id(), int(QMetaType::QString));
    fresh = planner.reviewLocalEvent(id).value("token").toString();
    QVERIFY(!fresh.isEmpty());
    planner.cancelLocalEventEdit(fresh);
    QCOMPARE(planner.updateLocalEvent(fresh, "2027-01-05", "11:30", "", "Canceled", ""), QString("stale"));
    fresh = planner.reviewLocalEvent(id).value("token").toString();
    QVERIFY(planner.removeEvent(id));
    QCOMPARE(planner.updateLocalEvent(fresh, "2027-01-05", "11:30", "", "Deleted", ""), QString("stale"));
    const auto file = dir.filePath("fixture.ics");
    QVERIFY(put(file, fixture));
    auto preview = planner.previewLabeledIcs(QUrl::fromLocalFile(file), "School");
    QCOMPARE(planner.confirmIcs(preview.value("token").toString()), 2);
    QVERIFY(planner.addReminder(QDateTime::currentMSecsSinceEpoch() + 3600000, "Reminder"));
    const auto original = planner.events();
    for (const auto &entry : original)
        QVERIFY(planner.reviewLocalEvent(entry.toMap().value("id").toString()).value("token").toString().isEmpty());
    QCOMPARE(planner.events(), original);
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
    body += meeting("unsupported", "RRULE:FREQ=HOURLY;COUNT=2\r\n");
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

void PlannerIcsTest::monthlyFiniteRecurrence()
{
    // Invalid dates are absent occurrences, not dates clamped to month end.
    // COUNT counts actual generated dates even when February has no such day.
    const auto endOfMonth = "BEGIN:VEVENT\r\nUID:month-end\r\nSUMMARY:Monthly\r\n"
        "DTSTART;VALUE=DATE:20271231\r\nDTEND;VALUE=DATE:20280102\r\n"
        "RRULE:FREQ=MONTHLY;COUNT=4\r\nEND:VEVENT\r\n";
    const auto parsed = PlannerIcs::parse(calendar(endOfMonth));
    QCOMPARE(parsed.error, QString());
    QCOMPARE(parsed.skipped, 0);
    QCOMPARE(parsed.events.size(), 4);
    const QStringList dates{"2027-12-31", "2028-01-31", "2028-03-31", "2028-05-31"};
    QSet<QString> keys;
    for (int i = 0; i < dates.size(); ++i) {
        const auto row = parsed.events.at(i).toMap();
        QCOMPARE(row.value("date").toString(), dates.at(i));
        QCOMPARE(row.value("endDate").toString(), QDate::fromString(dates.at(i), Qt::ISODate).addDays(2).toString(Qt::ISODate));
        QVERIFY(row.value("allDay").toBool());
        QVERIFY(!row.contains("at"));
        keys.insert(row.value("icsKey").toString());
    }
    QCOMPARE(keys.size(), 4);

    const auto leap = PlannerIcs::parse(calendar(meeting("leap", "RRULE:FREQ=MONTHLY;BYMONTHDAY=29;COUNT=3\r\n",
        "DTSTART;VALUE=DATE:20280129")));
    QCOMPARE(leap.events.size(), 3);
    QCOMPARE(leap.events.at(1).toMap().value("date"), QVariant("2028-02-29"));
    const auto nonLeap = PlannerIcs::parse(calendar(meeting("non-leap", "RRULE:FREQ=MONTHLY;COUNT=3\r\n",
        "DTSTART;VALUE=DATE:20270129")));
    QCOMPARE(nonLeap.events.size(), 3);
    QCOMPARE(nonLeap.events.at(1).toMap().value("date"), QVariant("2027-03-29"));

    // INTERVAL advances calendar months, including skipped invalid months.
    const auto interval = PlannerIcs::parse(calendar(meeting("every-other", "RRULE:FREQ=MONTHLY;INTERVAL=2;BYMONTHDAY=31;COUNT=3\r\n",
        "DTSTART;VALUE=DATE:20261231")));
    QCOMPARE(interval.events.size(), 3);
    QCOMPARE(interval.events.at(1).toMap().value("date"), QVariant("2027-08-31"));
    QCOMPARE(interval.events.at(2).toMap().value("date"), QVariant("2027-10-31"));
    const auto until = PlannerIcs::parse(calendar(meeting("until-month", "RRULE:FREQ=MONTHLY;UNTIL=20270515\r\n",
        "DTSTART;VALUE=DATE:20270131")));
    QCOMPARE(until.skipped, 0);
    QCOMPARE(until.events.size(), 2);
    QCOMPARE(until.events.last().toMap().value("date"), QVariant("2027-03-31"));
    const auto inclusive = PlannerIcs::parse(calendar(meeting("inclusive-month", "RRULE:FREQ=MONTHLY;UNTIL=20270531\r\n",
        "DTSTART;VALUE=DATE:20270131")));
    QCOMPARE(inclusive.events.size(), 3);
    QCOMPARE(inclusive.events.last().toMap().value("date"), QVariant("2027-05-31"));

    // Explicit IANA wall clock remains 09:00 across DST; UNTIL is an exact
    // inclusive UTC instant and DTEND keeps the original elapsed length.
    const QByteArray timed = "BEGIN:VEVENT\r\nUID:monthly-zone\r\nSUMMARY:Monthly seminar\r\n"
        "DTSTART;TZID=Europe/Warsaw:20270128T090000\r\nDTEND;TZID=Europe/Warsaw:20270128T100000\r\n"
        "RRULE:FREQ=MONTHLY;UNTIL=20270328T070000Z\r\nEND:VEVENT\r\n";
    const auto zoned = PlannerIcs::parse(calendar(timed));
    QCOMPARE(zoned.events.size(), 3);
    for (int i = 0; i < 3; ++i) {
        const auto row = zoned.events.at(i).toMap();
        QCOMPARE(row.value("at").toLongLong(), instant(QDate(2027,i+1,28), QTime(i==2 ? 7 : 8,0)));
        QCOMPARE(row.value("endsAt").toLongLong()-row.value("at").toLongLong(), qint64(3600000));
    }
    auto before = timed;
    before.replace("20270328T070000Z", "20270328T065959Z");
    QCOMPARE(PlannerIcs::parse(calendar(before)).events.size(), 2);
    const auto floating = PlannerIcs::parse(calendar(meeting("floating-month", "RRULE:FREQ=MONTHLY;COUNT=2\r\n",
        "DTSTART:20270131T123456")));
    QCOMPARE(floating.events.size(), 2);
    const auto local = QDateTime::fromMSecsSinceEpoch(floating.events.last().toMap().value("at").toLongLong());
    QCOMPARE(local.date(), QDate(2027,3,31));
    QCOMPARE(local.time(), QTime(12,34,56));
}

void PlannerIcsTest::monthlyDetachedAndExclusions()
{
    const auto master = meeting("monthly-series", "RRULE:FREQ=MONTHLY;COUNT=5\r\n",
        "DTSTART;VALUE=DATE:20270131");
    const auto generated = PlannerIcs::parse(calendar(master));
    QCOMPARE(generated.events.size(), 5); // Jan, Mar, May, Jul, Aug 31
    auto withExclusion = master;
    withExclusion.replace("END:VEVENT\r\n", "EXDATE;VALUE=DATE:20270531\r\nEND:VEVENT\r\n");
    const auto move = detached("monthly-series", "RECURRENCE-ID;VALUE=DATE:20270331",
        "SUMMARY:Moved monthly\r\nDTSTART;VALUE=DATE:20270402\r\n");
    const auto cancel = detached("monthly-series", "RECURRENCE-ID;VALUE=DATE:20270731", "STATUS:CANCELLED\r\n");
    const auto snapshot = calendar(move + withExclusion + cancel);
    const auto parsed = PlannerIcs::parse(snapshot);
    QCOMPARE(parsed.skipped, 0);
    QCOMPARE(parsed.events.size(), 3);
    QCOMPARE(parsed.events.at(0), generated.events.at(0));
    const auto moved = parsed.events.at(1).toMap();
    QCOMPARE(moved.value("date"), QVariant("2027-04-02"));
    QCOMPARE(moved.value("icsKey"), generated.events.at(1).toMap().value("icsKey"));
    QCOMPARE(parsed.events.at(2), generated.events.at(4));

    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, dir.path());
    Planner planner;
    const auto file = dir.filePath("monthly.ics");
    QVERIFY(put(file, snapshot));
    auto preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(preview.value("count").toInt(), 3);
    QCOMPARE(planner.confirmIcs(preview.value("token").toString()), 3);
    preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(preview.value("duplicates").toInt(), 3);
    QCOMPARE(preview.value("count").toInt(), 0);
}

void PlannerIcsTest::monthlySafety()
{
    const QByteArray date = "DTSTART;VALUE=DATE:20270131";
    const auto rejects = [](const QByteArray &body, int skipped = 1) {
        const auto parsed = PlannerIcs::parse(calendar(body + meeting("unrelated", "")));
        QCOMPARE(parsed.error, QString());
        QCOMPARE(parsed.skipped, skipped);
        QCOMPARE(parsed.events.size(), 1);
    };
    for (const QByteArray &rule : {
        QByteArray("FREQ=MONTHLY"), QByteArray("FREQ=MONTHLY;COUNT=2;UNTIL=20270331"),
        QByteArray("FREQ=MONTHLY;COUNT=2;BYMONTHDAY=30"), // DTSTART doesn't match
        QByteArray("FREQ=MONTHLY;COUNT=2;BYMONTHDAY=31,15"), QByteArray("FREQ=MONTHLY;COUNT=2;BYMONTHDAY=-1"),
        QByteArray("FREQ=MONTHLY;COUNT=2;BYMONTHDAY=0"), QByteArray("FREQ=MONTHLY;COUNT=2;BYMONTHDAY=32"),
        QByteArray("FREQ=MONTHLY;COUNT=2;BYMONTHDAY=+31"), QByteArray("FREQ=MONTHLY;COUNT=2;BYDAY=MO"),
        QByteArray("FREQ=MONTHLY;COUNT=2;BYSETPOS=-1"), QByteArray("FREQ=MONTHLY;COUNT=2;BYMONTH=1"),
        QByteArray("FREQ=MONTHLY;COUNT=2;WKST=SU"), QByteArray("FREQ=MONTHLY;COUNT=500"),
        QByteArray("FREQ=MONTHLY;COUNT=2;INTERVAL=61"), QByteArray("FREQ=MONTHLY;UNTIL=20350131;INTERVAL=60"),
        QByteArray("FREQ=DAILY;COUNT=2;BYMONTHDAY=31"), QByteArray("FREQ=WEEKLY;COUNT=2;BYMONTHDAY=31")})
        rejects(meeting("bad-month", "RRULE:" + rule + "\r\n", date));
    // Calendar dates without a valid day are skipped. DST gaps/folds for real
    // occurrences retain the existing strict policy: reject the whole series.
    rejects(meeting("month-gap", "RRULE:FREQ=MONTHLY;COUNT=3\r\n", "DTSTART;TZID=Europe/Warsaw:20270128T023000"));
    rejects(meeting("month-fold", "RRULE:FREQ=MONTHLY;COUNT=2\r\n", "DTSTART;TZID=Europe/Warsaw:20270831T023000"));
    const auto master = meeting("miss-month", "RRULE:FREQ=MONTHLY;COUNT=2\r\n", date);
    rejects(master + detached("miss-month", "RECURRENCE-ID;VALUE=DATE:20270228", "STATUS:CANCELLED\r\n"), 2);
    rejects(master + detached("miss-month", "RECURRENCE-ID;VALUE=DATE:20270531", "STATUS:CANCELLED\r\n"), 2);
    QCOMPARE(PlannerIcs::parse(calendar(meeting("month-cap", "RRULE:FREQ=MONTHLY;COUNT=60\r\n")
        + meeting("day-cap", "RRULE:FREQ=DAILY;COUNT=441\r\n"))).error, QString("size"));
}

void PlannerIcsTest::yearlyFiniteRecurrence()
{
    const QByteArray leap = "BEGIN:VEVENT\r\nUID:leap-year\r\nSUMMARY:Leap festival\r\n"
        "DTSTART;VALUE=DATE:20280229\r\nDTEND;VALUE=DATE:20280302\r\n"
        "RRULE:FREQ=YEARLY;COUNT=2\r\nEND:VEVENT\r\n";
    const auto parsed = PlannerIcs::parse(calendar(leap));
    QCOMPARE(parsed.error, QString());
    QCOMPARE(parsed.skipped, 0);
    QCOMPARE(parsed.events.size(), 2);
    const auto first = parsed.events.first().toMap(), second = parsed.events.last().toMap();
    QCOMPARE(first.value("date"), QVariant("2028-02-29"));
    QCOMPARE(second.value("date"), QVariant("2032-02-29"));
    QCOMPARE(second.value("endDate"), QVariant("2032-03-02"));
    QVERIFY(second.value("allDay").toBool());
    QVERIFY(!second.contains("at"));
    QVERIFY(first.value("icsKey") != second.value("icsKey"));

    auto explicitYear = leap;
    explicitYear.replace("COUNT=2", "COUNT=2;BYMONTH=2;BYMONTHDAY=29");
    QCOMPARE(PlannerIcs::parse(calendar(explicitYear)).events, parsed.events);
    auto monthOnly = leap;
    monthOnly.replace("COUNT=2", "COUNT=2;BYMONTH=2");
    QCOMPARE(PlannerIcs::parse(calendar(monthOnly)).events, parsed.events);
    auto leapInterval = leap;
    leapInterval.replace("COUNT=2", "COUNT=2;INTERVAL=2");
    QCOMPARE(PlannerIcs::parse(calendar(leapInterval)).events, parsed.events);

    auto leapUntil = leap;
    leapUntil.replace("COUNT=2","UNTIL=20320229");
    QCOMPARE(PlannerIcs::parse(calendar(leapUntil)).events, parsed.events);
    leapUntil.replace("20320229","20320228");
    QCOMPARE(PlannerIcs::parse(calendar(leapUntil)).events.size(), 1);
    auto leapExcluded = leap;
    leapExcluded.replace("END:VEVENT\r\n","EXDATE;VALUE=DATE:20280229\r\nEND:VEVENT\r\n");
    const auto remaining = PlannerIcs::parse(calendar(leapExcluded));
    QCOMPARE(remaining.skipped, 0);
    QCOMPARE(remaining.events.size(), 1);
    QCOMPARE(remaining.events.first(), parsed.events.last());

    // 2100 is not a leap year. A finite UNTIL inside the cap must not
    // invent Feb 28 or Mar 1 as replacement dates.
    const auto century = PlannerIcs::parse(calendar(meeting("century", "RRULE:FREQ=YEARLY;UNTIL=21010228\r\n",
        "DTSTART;VALUE=DATE:20960229")));
    QCOMPARE(century.skipped, 0);
    QCOMPARE(century.events.size(), 1);
    QCOMPARE(century.events.first().toMap().value("date"), QVariant("2096-02-29"));

    const auto step = PlannerIcs::parse(calendar(meeting("every-other-year", "RRULE:FREQ=YEARLY;INTERVAL=2;COUNT=3\r\n",
        "DTSTART;VALUE=DATE:20270131")));
    QCOMPARE(step.events.size(), 3);
    QCOMPARE(step.events.at(1).toMap().value("date"), QVariant("2029-01-31"));
    QCOMPARE(step.events.at(2).toMap().value("date"), QVariant("2031-01-31"));
    const auto zonedSource = QByteArray("BEGIN:VEVENT\r\nUID:annual-zone\r\nSUMMARY:Annual\r\n"
        "DTSTART;TZID=Europe/Warsaw:20270326T090000\r\nDTEND;TZID=Europe/Warsaw:20270326T103000\r\n"
        "RRULE:FREQ=YEARLY;UNTIL=20290326T070000Z\r\nEND:VEVENT\r\n");
    const auto zoned = PlannerIcs::parse(calendar(zonedSource));
    QCOMPARE(zoned.events.size(), 3);
    const QList<int> utcHours{8,7,7}; // Before DST in 2027, after the spring transition in 2028/29.
    for (int i=0;i<3;++i) {
        const auto row = zoned.events.at(i).toMap();
        QCOMPARE(row.value("at").toLongLong(), instant(QDate(2027+i,3,26), QTime(utcHours.at(i),0)));
        QCOMPARE(row.value("endsAt").toLongLong()-row.value("at").toLongLong(), qint64(5400000));
    }
    auto early = zonedSource;
    early.replace("20290326T070000Z", "20290326T065959Z");
    QCOMPARE(PlannerIcs::parse(calendar(early)).events.size(), 2);
    const auto floating = PlannerIcs::parse(calendar(meeting("annual-local","RRULE:FREQ=YEARLY;COUNT=2\r\n",
        "DTSTART:20270328T123456")));
    QCOMPARE(floating.events.size(), 2);
    const auto local = QDateTime::fromMSecsSinceEpoch(floating.events.last().toMap().value("at").toLongLong());
    QCOMPARE(local.date(), QDate(2028,3,28));
    QCOMPARE(local.time(), QTime(12,34,56));
}

void PlannerIcsTest::yearlyDetachedAndExclusions()
{
    const auto master = meeting("annual-series", "RRULE:FREQ=YEARLY;COUNT=5\r\n",
        "DTSTART;VALUE=DATE:20270131");
    const auto generated = PlannerIcs::parse(calendar(master));
    QCOMPARE(generated.events.size(), 5);
    auto withExclusion = master;
    withExclusion.replace("END:VEVENT\r\n", "EXDATE;VALUE=DATE:20290131\r\nEND:VEVENT\r\n");
    const auto move = detached("annual-series", "RECURRENCE-ID;VALUE=DATE:20280131",
        "SUMMARY:Moved yearly\r\nDTSTART;VALUE=DATE:20280202\r\n");
    const auto cancel = detached("annual-series", "RECURRENCE-ID;VALUE=DATE:20300131", "STATUS:CANCELLED\r\n");
    const auto snapshot = calendar(move + withExclusion + cancel);
    const auto parsed = PlannerIcs::parse(snapshot);
    QCOMPARE(parsed.skipped, 0);
    QCOMPARE(parsed.events.size(), 3);
    QCOMPARE(parsed.events.first(), generated.events.first());
    QCOMPARE(parsed.events.at(1).toMap().value("date"), QVariant("2028-02-02"));
    QCOMPARE(parsed.events.at(1).toMap().value("icsKey"), generated.events.at(1).toMap().value("icsKey"));
    QCOMPARE(parsed.events.last(), generated.events.last());

    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, dir.path());
    QCoreApplication::setOrganizationName("PrizmaIcsTest");
    QCoreApplication::setApplicationName("Calendar");
    Planner planner;
    const auto file = dir.filePath("annual.ics");
    QVERIFY(put(file, snapshot));
    auto preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(preview.value("count").toInt(), 3);
    QCOMPARE(planner.confirmIcs(preview.value("token").toString()), 3);
    preview = planner.previewIcs(QUrl::fromLocalFile(file));
    QCOMPARE(preview.value("duplicates").toInt(), 3);
    QCOMPARE(preview.value("count").toInt(), 0);
}

void PlannerIcsTest::yearlySafety()
{
    const QByteArray date = "DTSTART;VALUE=DATE:20270131";
    const auto rejects = [](const QByteArray &body, int skipped = 1) {
        const auto parsed = PlannerIcs::parse(calendar(body + meeting("unrelated", "")));
        QCOMPARE(parsed.error, QString());
        QCOMPARE(parsed.skipped, skipped);
        QCOMPARE(parsed.events.size(), 1);
    };
    for (const QByteArray &rule : {
        QByteArray("FREQ=YEARLY"), QByteArray("FREQ=YEARLY;COUNT=2;UNTIL=20290131"),
        QByteArray("FREQ=YEARLY;COUNT=2;BYMONTH=2"), QByteArray("FREQ=YEARLY;COUNT=2;BYMONTH=1,2"),
        QByteArray("FREQ=YEARLY;COUNT=2;BYMONTH=0"), QByteArray("FREQ=YEARLY;COUNT=2;BYMONTH=13"),
        QByteArray("FREQ=YEARLY;COUNT=2;BYMONTH=+1"), QByteArray("FREQ=YEARLY;COUNT=2;BYMONTHDAY=31"),
        QByteArray("FREQ=YEARLY;COUNT=2;BYMONTH=1;BYMONTHDAY=30"),
        QByteArray("FREQ=YEARLY;COUNT=2;BYMONTH=1;BYMONTHDAY=31,15"),
        QByteArray("FREQ=YEARLY;COUNT=2;BYMONTH=1;BYMONTHDAY=-1"),
        QByteArray("FREQ=YEARLY;COUNT=2;BYMONTH=1;BYMONTHDAY=+31"),
        QByteArray("FREQ=YEARLY;COUNT=2;BYDAY=MO"), QByteArray("FREQ=YEARLY;COUNT=2;BYWEEKNO=1"),
        QByteArray("FREQ=YEARLY;COUNT=2;BYYEARDAY=31"), QByteArray("FREQ=YEARLY;COUNT=2;BYSETPOS=1"),
        QByteArray("FREQ=YEARLY;COUNT=2;WKST=SU"), QByteArray("FREQ=YEARLY;COUNT=2;INTERVAL=6"),
        QByteArray("FREQ=YEARLY;COUNT=500"), QByteArray("FREQ=YEARLY;UNTIL=20350131"),
        QByteArray("FREQ=DAILY;COUNT=2;BYMONTH=1"), QByteArray("FREQ=WEEKLY;COUNT=2;BYMONTH=1")})
        rejects(meeting("bad-year", "RRULE:" + rule + "\r\n", date));
    rejects(meeting("leap-over-cap","RRULE:FREQ=YEARLY;COUNT=3\r\n","DTSTART;VALUE=DATE:20280229"));
    rejects(meeting("century-skip","RRULE:FREQ=YEARLY;COUNT=2\r\n","DTSTART;VALUE=DATE:20960229"));
    rejects(meeting("year-gap","RRULE:FREQ=YEARLY;COUNT=2\r\n","DTSTART;TZID=Europe/Warsaw:20260328T023000"));
    rejects(meeting("year-fold","RRULE:FREQ=YEARLY;COUNT=2\r\n","DTSTART;TZID=Europe/Warsaw:20271029T023000"));
    const auto master = meeting("miss-year", "RRULE:FREQ=YEARLY;COUNT=2\r\n", "DTSTART;VALUE=DATE:20280229");
    rejects(master + detached("miss-year", "RECURRENCE-ID;VALUE=DATE:20290228", "STATUS:CANCELLED\r\n"), 2);
    rejects(master + detached("miss-year", "RECURRENCE-ID;VALUE=DATE:20360229", "STATUS:CANCELLED\r\n"), 2);
    QCOMPARE(PlannerIcs::parse(calendar(meeting("year-cap", "RRULE:FREQ=YEARLY;COUNT=3\r\n")
        + meeting("day-cap", "RRULE:FREQ=DAILY;COUNT=498\r\n"))).error, QString("size"));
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
