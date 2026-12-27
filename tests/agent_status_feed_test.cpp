#include "agent_status_feed.h"
#include <QTest>
#include <QTemporaryDir>
class AgentFeedTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void snapshots() {
        const qint64 now = 1800000000000;
        const auto result = AgentStatusFeed::parse(R"({"version":1,"agents":[{"id":"private-id","label":"Worker A","state":"question","updatedAt":1800000000000,"command":"rm -rf /","session":"secret"},{"id":"approval","label":"Worker B","state":"approval","updatedAt":1800000000000},{"id":"done","label":"Worker C","state":"finished","updatedAt":1800000000000}]})", now);
        QCOMPARE(result.status, QString("ready"));
        QCOMPARE(result.rows.size(), 3);
        const auto first = result.rows.first().toMap();
        QCOMPARE(first.value("phase").toString(), QString("question"));
        QVERIFY(!first.value("actionable").toBool());
        QVERIFY(!first.contains("command"));
        QVERIFY(!first.value("session").toString().contains("private-id"));
        QVERIFY(!first.contains("cwd"));
        QCOMPARE(AgentStatusFeed::parse(R"({"version":1,"agents":[{"id":"x","label":"X","state":"running","updatedAt":1800000000000}]})", now + AgentStatusFeed::maxAge).status, QString("stale"));
    }
    void invalid() {
        for (const QByteArray bytes : {QByteArray("{}"), QByteArray(R"({"version":1,"agents":[{"id":"x","label":"<x>","state":"running","updatedAt":1800000000000}]})"), QByteArray(R"({"version":1,"agents":[{"id":"x","label":"A","state":"running","updatedAt":1800000000000},{"id":"x","label":"B","state":"approval","updatedAt":1800000000000}]})"), QByteArray(AgentStatusFeed::maxBytes + 1, 'a')})
            QCOMPARE(AgentStatusFeed::parse(bytes, 1800000000000).status, QString("invalid"));
        QCOMPARE(AgentStatusFeed::readLocal("https://example.test/feed.json", 1800000000000).status, QString("unavailable"));
    }
};
QTEST_GUILESS_MAIN(AgentFeedTest)
#include "agent_status_feed_test.moc"
