#include "usage_limits.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QFile>
#include <QSettings>
#include <QTemporaryDir>
#include <QTest>

class LimitsTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void optIn();
    void multipleAccounts();
    void invalidAndExpired();
    void legacyUnchanged();
};
namespace {
bool put(const QString &path, const QByteArray &bytes)
{
    QFile file(path);
    return file.open(QIODevice::WriteOnly | QIODevice::Truncate) && file.write(bytes) == bytes.size();
}
}
void LimitsTest::optIn()
{
    QTemporaryDir temp;
    QVERIFY(temp.isValid());
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, temp.path());
    QCoreApplication::setApplicationName("UsageLimitsTest");
    QCoreApplication::setOrganizationName("PrizmaTests");
    qputenv("T3CODE_HOME", temp.path().toUtf8());
    const auto path = temp.filePath("quota.json");
    QVERIFY(put(path, R"({"name":"Personal","windows":[{"label":"Day","used":21}]})"));
    UsageLimits dormant(false);
    QVERIFY(!dormant.customFeedSupported());
    QVERIFY(!dormant.chooseCustomFeed(QUrl::fromLocalFile(path)));
    {
        UsageLimits live(true);
        QVERIFY(!live.customFeedEnabled());
        QVERIFY(!live.chooseCustomFeed(QUrl("https://example.test/quota.json")));
        QVERIFY(live.chooseCustomFeed(QUrl::fromLocalFile(path)));
        QCOMPARE(live.customFeedStatus(), QString("ready"));
        QCOMPARE(live.limits().size(), 1);
    }
    UsageLimits restored(true);
    restored.refresh();
    QVERIFY(restored.customFeedEnabled());
    QCOMPARE(restored.limits().size(), 1);
    QVERIFY(put(path, "{"));
    restored.refresh();
    QCOMPARE(restored.customFeedStatus(), QString("invalid"));
    QVERIFY(restored.limits().isEmpty());
    restored.removeCustomFeed();
    QVERIFY(!restored.customFeedEnabled());
    QCOMPARE(restored.customFeedStatus(), QString("disabled"));
}
void LimitsTest::multipleAccounts()
{
    QTemporaryDir temp;
    const auto path = temp.filePath("quota.json");
    const auto now = QDateTime::currentMSecsSinceEpoch();
    const auto resets = QString::number(now / 1000 + 1000);
    const QByteArray bytes = QString(R"({"accounts":[{"name":"Budget","windows":[{"label":"Tokens","used":40,"of":200,"resets_at":%1,"minutes":43200},{"label":"Daily","used":67}]},{"name":"Work","windows":[{"label":"Weekly","used":91,"resets_at":"2099-01-01T00:00:00Z"}]}]})").arg(resets).toUtf8();
    QVERIFY(put(path, bytes));
    const auto results = UsageLimits::readCustom(path, now);
    QCOMPARE(results.status, QString("ready"));
    QCOMPARE(results.rows.size(), 2);
    QCOMPARE(results.rows.first().toMap().value("source").toString(), QString("Local · Budget"));
    const auto windows = results.rows.first().toMap().value("windows").toList();
    QCOMPARE(windows.size(), 2);
    QCOMPARE(windows.first().toMap().value("used").toInt(), 20);
    QCOMPARE(windows.last().toMap().value("resetsAt").toLongLong(), qint64(0));
    QCOMPARE(windows.first().toMap().value("resetsAt").toLongLong(), resets.toLongLong() * 1000);
    QVERIFY(put(path, R"([{"name":"Solo","windows":[{"label":"A","used":128}]}])"));
    QCOMPARE(UsageLimits::readCustom(path, now).rows.first().toMap().value("windows").toList().first().toMap().value("used").toInt(), 100);
}
void LimitsTest::invalidAndExpired()
{
    QTemporaryDir temp;
    const auto path = temp.filePath("quota.json");
    const auto now = QDateTime::currentMSecsSinceEpoch();
    for (const QByteArray data : {QByteArray("{}"), QByteArray("[]"),
        QByteArray(R"({"name":"Solo","windows":[{"label":"X","used":1,"of":0}]})"),
        QByteArray(R"({"name":"<html>","windows":[{"label":"X","used":1}]})"),
        QByteArray(R"({"name":"Solo","windows":[{"label":"X","used":-1}]})"),
        QByteArray(R"({"name":"Solo","windows":[{"label":"X","used":1,"resets_at":"bad"}]})"),
        QByteArray(R"([{"name":"Solo","windows":[{"label":"X","used":1}]},{"name":"solo","windows":[{"label":"X","used":2}]}])"),
        QByteArray(128 * 1024 + 1, 'x')}) {
        QVERIFY(put(path, data));
        const auto result = UsageLimits::readCustom(path, now);
        QCOMPARE(result.status, QString("invalid"));
        QVERIFY(result.rows.isEmpty());
    }
    QVERIFY(put(path, R"({"name":"Solo","windows":[{"label":"X","used":1,"resets_at":"2020-01-01"}]})"));
    QCOMPARE(UsageLimits::readCustom(path, now).status, QString("stale"));
    QVERIFY(put(path, R"({"name":"Solo","windows":[{"label":"X","used":1}],"checked_at":"2020-01-01T00:00:00Z"})"));
    QCOMPARE(UsageLimits::readCustom(path, now).status, QString("stale"));
    QVERIFY(put(path, R"({"name":"Solo","windows":[{"label":"X","used":1}]})"));
    QCOMPARE(UsageLimits::readCustom(path, now + 16*60*1000).status, QString("stale"));
    QCOMPARE(UsageLimits::readCustom(temp.filePath("missing.json"), now).status, QString("unavailable"));
}
void LimitsTest::legacyUnchanged()
{
    QTemporaryDir temp;
    QVERIFY(put(temp.filePath("codex.json"), R"({"usageLimits":{"checkedAt":"2026-10-01T00:00:00.000Z","windows":[{"usedPercent":10,"resetsAt":"2030-01-01T00:00:00.000Z"}]}})"));
    QVERIFY(put(temp.filePath("codex_other.json"), R"({"usageLimits":{"checkedAt":"2026-10-02T00:00:00.000Z","windows":[{"usedPercent":39,"resetsAt":"2030-01-01T00:00:00.000Z"}]}})"));
    auto rows = UsageLimits::read(temp.path(), 1800000000000);
    QCOMPARE(rows.size(), 1);
    QCOMPARE(rows.first().toMap().value("windows").toList().first().toMap().value("used").toInt(), 39);
}
QTEST_GUILESS_MAIN(LimitsTest)
#include "usage_limits_test.moc"
