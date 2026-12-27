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
    void scopedObservationMetadata() {
        const qint64 now = 1800000000000;
        const auto result = AgentStatusFeed::parse(R"({"version":1,"agents":[{"id":"a","label":"Worker A","state":"running","updatedAt":1800000000000,"startedAt":1799999940000,"provider":"codex","workspace":{"id":"workspace-one","label":"Game"},"task":"Review animation","session":"private-session"},{"id":"b","label":"Worker B","state":"question","updatedAt":1800000000000,"provider":"claude","workspace":{"id":"workspace-two","label":"Game"}},{"id":"c","label":"Worker C","state":"finished","updatedAt":1800000000000}]})", now);
        QCOMPARE(result.status, QString("ready"));
        QCOMPARE(result.rows.size(), 3);
        const auto a = result.rows.at(0).toMap(), b = result.rows.at(1).toMap(), c = result.rows.at(2).toMap();
        QCOMPARE(a.value("agentProvider").toString(), QString("codex"));
        QCOMPARE(a.value("agentTask").toString(), QString("Review animation"));
        QCOMPARE(a.value("agentElapsedMs").toLongLong(), qint64(60000));
        QCOMPARE(a.value("agentWorkspaceLabel").toString(), QString("Game"));
        QVERIFY(!a.value("agentWorkspaceKey").toString().contains("workspace-one"));
        QVERIFY(a.value("agentWorkspaceKey") != b.value("agentWorkspaceKey"));
        QVERIFY(!c.contains("agentElapsedMs"));
        QVERIFY(!a.value("actionable").toBool());
        QCOMPARE(a.value("source").toString(), QString("Agent"));
    }
    void optionalMetadataDoesNotInventOrLeak() {
        const qint64 now = 1800000000000;
        const auto result = AgentStatusFeed::parse(R"({"version":1,"agents":[{"id":"a","label":"A","state":"running","updatedAt":1800000000000,"startedAt":1800000000001,"provider":"private@example.test","workspace":{"id":"same","label":"One"},"task":"/home/private/file"},{"id":"b","label":"B","state":"running","updatedAt":1800000000000,"workspace":{"id":"same","label":"Two"},"task":"token=secret"},{"id":"c","label":"C","state":"finished","updatedAt":1799999999999,"workspace":{"id":"x","label":"/home/private"}}]})", now);
        QCOMPARE(result.status, QString("ready"));
        QCOMPARE(result.rows.size(), 3);
        for (const auto &entry : result.rows) {
            const auto row = entry.toMap();
            QVERIFY(!row.contains("agentWorkspaceKey"));
            QVERIFY(!row.contains("agentElapsedMs"));
            QVERIFY(!row.contains("agentTask"));
            QVERIFY(!row.contains("agentProvider"));
        }
    }
    void invalid() {
        for (const QByteArray bytes : {QByteArray("{}"), QByteArray(R"({"version":1,"agents":[{"id":"x","label":"<x>","state":"running","updatedAt":1800000000000}]})"), QByteArray(R"({"version":1,"agents":[{"id":"x","label":"A","state":"running","updatedAt":1800000000000},{"id":"x","label":"B","state":"approval","updatedAt":1800000000000}]})"), QByteArray(AgentStatusFeed::maxBytes + 1, 'a')})
            QCOMPARE(AgentStatusFeed::parse(bytes, 1800000000000).status, QString("invalid"));
        QCOMPARE(AgentStatusFeed::readLocal("https://example.test/feed.json", 1800000000000).status, QString("unavailable"));
    }
};
QTEST_GUILESS_MAIN(AgentFeedTest)
#include "agent_status_feed_test.moc"
