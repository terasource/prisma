#include "usage_limits.h"
#include "limit_feed_transport.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QFile>
#include <QDir>
#include <QSettings>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QSignalSpy>
#include <cstring>
#include <QTemporaryDir>
#include <QTest>

class LimitsTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void optIn();
    void multipleAccounts();
    void invalidAndExpired();
    void legacyUnchanged();
    void runwayRequiresReliablePace();
    void runwayClearsForAmbiguousStream();
    void httpsPolicy();
    void httpsOptInAndCancellation();
    void httpsReplyBoundaries();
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
void LimitsTest::runwayRequiresReliablePace()
{
    const qint64 now = 1800000000000, minute = 60000, reset = now + 60*minute;
    const QVariantMap window{{"label", "Daily"}, {"minutes", 300}, {"resetsAt", reset}, {"used", 50}, {"paceEligible", true}};
    QVariantMap oldWindow = window;
    oldWindow["used"] = 40;
    const QVariantMap old{{"source", "Claude Code"}, {"checkedAt", now - 5*minute}, {"windows", QVariantList{oldWindow}}};
    const QVariantMap current{{"source", "Claude Code"}, {"checkedAt", now}, {"windows", QVariantList{window}}};
    QCOMPARE(UsageLimits::estimateExhaustion(old, current, window, now), now + 25*minute);
    QCOMPARE(UsageLimits::estimateExhaustion(old, current, window, now + 11*minute), qint64(0));
    auto changed = old;
    changed["checkedAt"] = now - minute;
    QCOMPARE(UsageLimits::estimateExhaustion(changed, current, window, now), qint64(0));
    changed = old;
    changed["windows"] = QVariantList{oldWindow, oldWindow};
    QCOMPARE(UsageLimits::estimateExhaustion(changed, current, window, now), qint64(0));
    changed = old; oldWindow["used"] = 49; changed["windows"] = QVariantList{oldWindow};
    QCOMPARE(UsageLimits::estimateExhaustion(changed, current, window, now), qint64(0));
    oldWindow["used"] = 40; oldWindow["resetsAt"] = reset + minute; changed["windows"] = QVariantList{oldWindow};
    QCOMPARE(UsageLimits::estimateExhaustion(changed, current, window, now), qint64(0));
    auto noReset = window; noReset["resetsAt"] = 0;
    QCOMPARE(UsageLimits::estimateExhaustion(old, current, noReset, now), qint64(0));
    auto slow = window; slow["used"] = 42;
    auto slowRow = current; slowRow["windows"] = QVariantList{slow};
    QCOMPARE(UsageLimits::estimateExhaustion(old, slowRow, slow, now), qint64(0));
}
void LimitsTest::runwayClearsForAmbiguousStream()
{
    QTemporaryDir temp;
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, temp.path());
    qputenv("T3CODE_HOME", temp.path().toUtf8());
    QVERIFY(QDir(temp.path()).mkdir("caches"));
    const auto path = temp.filePath("caches/codex_1.json");
    const auto now = QDateTime::currentDateTimeUtc();
    const auto reading = [&](int used, int age) {
        return QString(R"({"usageLimits":{"checkedAt":"%1","windows":[{"label":"Session","windowDurationMins":300,"usedPercent":%2,"resetsAt":"%3"}]}})")
            .arg(now.addSecs(-age).toString(Qt::ISODateWithMs)).arg(used).arg(now.addSecs(3600).toString(Qt::ISODateWithMs)).toUtf8();
    };
    QVERIFY(put(path, reading(40, 300)));
    UsageLimits limits(true);
    limits.refresh();
    const auto estimate = [&]() { return limits.limits().first().toMap().value("windows").toList().first().toMap().value("estimatedExhaustionAt").toLongLong(); };
    QCOMPARE(estimate(), qint64(0));
    QVERIFY(put(path, reading(50, 0)));
    limits.refresh();
    QVERIFY(estimate() > 0);
    limits.refresh();
    QVERIFY(estimate() > 0);
    const auto other = temp.filePath("caches/codex_2.json");
    QVERIFY(put(other, reading(55, 1)));
    limits.refresh();
    QCOMPARE(estimate(), qint64(0));
    QVERIFY(QFile::remove(other));
    limits.refresh();
    QCOMPARE(estimate(), qint64(0));
}
class FakeFeed final : public LimitFeedTransport {
public:
    QList<QPair<QUrl, quint64>> requests;
    int cancellations = 0;
    void fetch(const QUrl &url, quint64 id) override { requests.append({url, id}); }
    void cancel() override { ++cancellations; }
    void deliver(quint64 id, const QByteArray &bytes, const QString &error = {}) {
        Q_EMIT completed(id, bytes, error);
    }
};

void LimitsTest::httpsPolicy()
{
    for (const auto &bad : {"http://example.test/limits", "file:///tmp/limits.json", "https://user:pass@example.test/limits",
         "https://@example.test/", "https://example.test/?token=abc", "https://example.test/#key", "https://", " https://example.test/"})
        QVERIFY2(HttpsLimitFeedTransport::allowedUrl(bad).isEmpty(), bad);
    const auto url = HttpsLimitFeedTransport::allowedUrl("https://example.test:8443/limits.json");
    QVERIFY(!url.isEmpty());
    const auto request = HttpsLimitFeedTransport::requestFor(url);
    QCOMPARE(request.attribute(QNetworkRequest::RedirectPolicyAttribute).toInt(), int(QNetworkRequest::ManualRedirectPolicy));
    QCOMPARE(request.attribute(QNetworkRequest::CookieLoadControlAttribute).toInt(), int(QNetworkRequest::Manual));
    QCOMPARE(request.attribute(QNetworkRequest::CookieSaveControlAttribute).toInt(), int(QNetworkRequest::Manual));
    QCOMPARE(request.attribute(QNetworkRequest::AuthenticationReuseAttribute).toInt(), int(QNetworkRequest::Manual));
    QCOMPARE(request.attribute(QNetworkRequest::CacheLoadControlAttribute).toInt(), int(QNetworkRequest::AlwaysNetwork));
    QCOMPARE(request.rawHeader("Accept-Encoding"), QByteArray("identity"));
    QVERIFY(!request.hasRawHeader("Authorization"));
    QVERIFY(!request.hasRawHeader("Cookie"));
    QCOMPARE(request.transferTimeout(), 10000);
}

void LimitsTest::httpsOptInAndCancellation()
{
    QTemporaryDir temp;
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, temp.path());
    QCoreApplication::setApplicationName("HttpsLimitsTest");
    QCoreApplication::setOrganizationName("PrizmaTests");
    qputenv("T3CODE_HOME", temp.path().toUtf8());
    FakeFeed fake;
    UsageLimits dormant(false, nullptr, &fake);
    QVERIFY(!dormant.chooseCustomHttps("https://example.test/limits"));
    UsageLimits live(true, nullptr, &fake);
    live.refresh();
    QVERIFY(fake.requests.isEmpty());
    QVERIFY(!live.chooseCustomHttps("https://example.test/?key=secret"));
    QVERIFY(fake.requests.isEmpty());
    QVERIFY(live.chooseCustomHttps("https://example.test/limits"));
    QCOMPARE(fake.requests.size(), 1);
    QCOMPARE(live.customFeedKind(), QString("https"));
    QCOMPARE(live.customFeedStatus(), QString("loading"));
    live.refresh(); // no duplicate in-flight request
    QCOMPARE(fake.requests.size(), 1);
    auto id = fake.requests.last().second;
    fake.deliver(id, R"({"name":"Remote","windows":[{"label":"Day","used":22}]})");
    QCOMPARE(live.customFeedStatus(), QString("invalid")); // require source timestamp
    QVERIFY(live.limits().isEmpty());
    live.refresh();
    id = fake.requests.last().second;
    const auto now = QString::number(QDateTime::currentMSecsSinceEpoch() / 1000).toUtf8();
    const auto valid = QByteArray(R"({"checked_at":)") + now + R"(,"name":"Remote","windows":[{"label":"Day","used":22},{"label":"Week","used":15}]})";
    fake.deliver(id, valid);
    QCOMPARE(live.customFeedStatus(), QString("ready"));
    QCOMPARE(live.limits().size(), 1);
    QCOMPARE(live.limits().first().toMap().value("source").toString(), QString("HTTPS · Remote"));
    live.refresh();
    const auto reset = QString::number(QDateTime::currentMSecsSinceEpoch() + 180).toUtf8();
    const auto expiring = QByteArray(R"({"checked_at":)") + now + R"(,"name":"Remote","windows":[{"label":"Short","used":42,"resets_at":)" + reset + R"(},{"label":"Long","used":15}]})";
    fake.deliver(fake.requests.last().second, expiring);
    QCOMPARE(live.limits().first().toMap().value("windows").toList().size(), 2);
    const auto countBeforeExpiry = fake.requests.size();
    QTRY_COMPARE_WITH_TIMEOUT(live.limits().first().toMap().value("windows").toList().size(), 1, 1000);
    QCOMPARE(fake.requests.size(), countBeforeExpiry); // expiry does not hammer the endpoint
    live.refresh();
    id = fake.requests.last().second;
    QCOMPARE(live.customFeedStatus(), QString("refreshing"));
    QCOMPARE(live.limits().size(), 1);
    fake.deliver(id, {}, "unavailable");
    QCOMPARE(live.customFeedStatus(), QString("unavailable"));
    QVERIFY(live.limits().isEmpty());
    live.refresh();
    id = fake.requests.last().second;
    fake.deliver(id, R"({"checked_at":"2020-01-01T00:00:00Z","name":"Old","windows":[{"label":"Day","used":1}]})");
    QCOMPARE(live.customFeedStatus(), QString("stale"));
    live.refresh();
    id = fake.requests.last().second;
    fake.deliver(id, QByteArray(LimitFeedTransport::maxBytes + 1, 'x'));
    QCOMPARE(live.customFeedStatus(), QString("invalid"));
    live.refresh();
    id = fake.requests.last().second;
    const auto path = temp.filePath("local.json");
    QVERIFY(put(path, R"({"name":"Local fixture","windows":[{"label":"X","used":20}]})"));
    QVERIFY(live.chooseCustomFeed(QUrl::fromLocalFile(path)));
    QCOMPARE(live.customFeedKind(), QString("file"));
    fake.deliver(id, valid); // stale reply after source switch cannot change readings
    QCOMPARE(live.limits().first().toMap().value("source").toString(), QString("Local · Local fixture"));
    QVERIFY(live.chooseCustomHttps("https://example.test/limits"));
    id = fake.requests.last().second;
    const auto cancelled = fake.cancellations;
    live.removeCustomFeed();
    QVERIFY(fake.cancellations > cancelled);
    QVERIFY(!live.customFeedEnabled());
    fake.deliver(id, valid);
    QVERIFY(live.limits().isEmpty());
    QCOMPARE(live.customFeedStatus(), QString("disabled"));
    const auto requests = fake.requests.size();
    QTest::qWait(20);
    live.refresh();
    QCOMPARE(fake.requests.size(), requests);
}

class MemoryReply final : public QNetworkReply {
public:
    MemoryReply(const QNetworkRequest &req, int status, QByteArray body, qint64 declared,
                QByteArray encoding, bool hanging, QObject *parent)
        : QNetworkReply(parent), bytes(std::move(body))
    {
        setRequest(req);
        setUrl(req.url());
        setOperation(QNetworkAccessManager::GetOperation);
        open(QIODevice::ReadOnly | QIODevice::Unbuffered);
        setAttribute(QNetworkRequest::HttpStatusCodeAttribute, status);
        if (status == 302) setAttribute(QNetworkRequest::RedirectionTargetAttribute, QUrl("http://unsafe.test/"));
        if (declared >= 0) setHeader(QNetworkRequest::ContentLengthHeader, declared);
        if (!encoding.isEmpty()) setRawHeader("Content-Encoding", encoding);
        if (!hanging) QTimer::singleShot(0, this, [this] {
            Q_EMIT metaDataChanged();
            if (isFinished()) return;
            Q_EMIT readyRead();
            if (isFinished()) return;
            setFinished(true);
            Q_EMIT finished();
        });
    }
    void abort() override {
        setFinished(true);
        Q_EMIT finished();
    }
    bool isSequential() const override { return true; }
    qint64 bytesAvailable() const override { return bytes.size() - offset + QNetworkReply::bytesAvailable(); }
protected:
    qint64 readData(char *data, qint64 maximum) override {
        const qint64 count = qMin(maximum, bytes.size() - offset);
        if (count <= 0) return -1;
        std::memcpy(data, bytes.constData() + offset, size_t(count));
        offset += count;
        return count;
    }
private:
    QByteArray bytes;
    qint64 offset = 0;
};

class FakeNetwork final : public QNetworkAccessManager {
public:
    int status = 200, requests = 0;
    QByteArray body = "fixture", encoding;
    qint64 declaredSize = -1;
    bool hanging = false;
protected:
    QNetworkReply *createRequest(Operation op, const QNetworkRequest &request, QIODevice *) override {
        Q_ASSERT(op == GetOperation);
        ++requests;
        return new MemoryReply(request, status, body, declaredSize, encoding, hanging, this);
    }
};

void LimitsTest::httpsReplyBoundaries()
{
    FakeNetwork network;
    HttpsLimitFeedTransport transport(nullptr, &network, 35);
    QSignalSpy spy(&transport, &LimitFeedTransport::completed);
    const QUrl url("https://example.test/limits.json");
    transport.fetch(url, 1);
    QTRY_COMPARE_WITH_TIMEOUT(spy.size(), 1, 300);
    QCOMPARE(spy.takeFirst().at(1).toByteArray(), QByteArray("fixture"));
    network.status = 302;
    transport.fetch(url, 2);
    QTRY_COMPARE_WITH_TIMEOUT(spy.size(), 1, 300);
    QCOMPARE(spy.takeFirst().at(2).toString(), QString("unavailable"));
    QCOMPARE(network.requests, 2); // redirect is never followed
    network.status = 200;
    network.body = QByteArray(LimitFeedTransport::maxBytes + 1, 'x');
    transport.fetch(url, 3);
    QTRY_COMPARE_WITH_TIMEOUT(spy.size(), 1, 300);
    QCOMPARE(spy.takeFirst().at(2).toString(), QString("invalid"));
    network.body = "fixture";
    network.declaredSize = LimitFeedTransport::maxBytes + 1;
    transport.fetch(url, 4);
    QTRY_COMPARE_WITH_TIMEOUT(spy.size(), 1, 300);
    QCOMPARE(spy.takeFirst().at(2).toString(), QString("invalid"));
    network.declaredSize = -1;
    network.encoding = "gzip";
    transport.fetch(url, 5);
    QTRY_COMPARE_WITH_TIMEOUT(spy.size(), 1, 300);
    QCOMPARE(spy.takeFirst().at(2).toString(), QString("invalid"));
    network.encoding.clear();
    network.hanging = true;
    transport.fetch(url, 6);
    QTRY_COMPARE_WITH_TIMEOUT(spy.size(), 1, 300);
    QCOMPARE(spy.takeFirst().at(2).toString(), QString("unavailable"));
    transport.fetch(url, 7);
    transport.cancel();
    QTest::qWait(80);
    QVERIFY(spy.isEmpty());
    QCOMPARE(network.requests, 7);
}

QTEST_GUILESS_MAIN(LimitsTest)
#include "usage_limits_test.moc"
