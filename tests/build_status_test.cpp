#include "build_status.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTemporaryDir>
#include <QTest>

namespace {
constexpr qint64 now = 1800000000000;
QJsonObject run(QString id, QString state, QString kind = "build", qint64 age = 1000)
{
    QJsonObject row{{"version", 2}, {"runId", id}, {"state", state}, {"kind", kind}, {"project", "Fixture"},
        {"startedAt", now-60000}, {"updatedAt", now-age}, {"durationMs", 60000-age}, {"log", id + ".log"}};
    if (state == "finished") { row.insert("finishedAt", now-age); row.insert("exitCode", 0); }
    return row;
}
bool write(const QString &path, const QByteArray &data)
{
    QFile file(path); return file.open(QIODevice::WriteOnly|QIODevice::Truncate) && file.write(data) == data.size();
}
}
class BuildStatusTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void scopedHistoryAndExactReference() {
        QTemporaryDir temp;
        QDir folder(temp.path());
        QVERIFY(folder.mkpath("one/game")); QVERIFY(folder.mkpath("two/game")); QVERIFY(folder.mkpath("data/logs"));
        const auto base = folder.filePath("data"), one = folder.filePath("one/game"), two = folder.filePath("two/game");
        const auto key = QCryptographicHash::hash(QFile::encodeName(one), QCryptographicHash::Sha256).toHex();
        const auto scoped = QDir(base).filePath("projects/" + QString::fromLatin1(key));
        QVERIFY(QDir().mkpath(scoped));
        const QString old(32,'a'), fresh(32,'b'), running(32,'c'), expired(32,'d');
        const QJsonArray entries{run(old,"finished","build",2000),run(fresh,"finished","build"),run(running,"running","test"),run(expired,"running","test",31000)};
        QVERIFY(write(QDir(scoped).filePath("history-v2.json"), QJsonDocument(QJsonObject{{"version",2},{"runs",entries}}).toJson()));
        for (const auto &id : {old,fresh,running,expired}) QVERIFY(write(QDir(base).filePath("logs/"+id+".log"), "synthetic"));
        const auto snapshot = BuildStatus::read(base, one, now);
        QCOMPARE(snapshot.latest.size(), 1);
        QCOMPARE(snapshot.latest.first().toMap().value("log").toString(), fresh+".log");
        QCOMPARE(snapshot.history.size(), 2);
        QCOMPARE(snapshot.running.size(), 1);
        QVERIFY(!snapshot.running.first().toMap().contains("log"));
        QVERIFY(!BuildStatus::logPath(base, old+".log", snapshot).isEmpty());
        QVERIFY(BuildStatus::logPath(base, running+".log", snapshot).isEmpty());
        QVERIFY(BuildStatus::logPath(base, "../private", snapshot).isEmpty());
        QVERIFY(BuildStatus::read(base, two, now).history.isEmpty());
        QVERIFY(BuildStatus::logPath(base, old+".log", BuildStatus::read(base, two, now)).isEmpty());
        QVERIFY(BuildStatus::read(base, {}, now).history.isEmpty());
    }
    void legacyAndStale() {
        QTemporaryDir temp;
        const auto base = temp.path();
        const QString id(32,'a');
        auto old = run(id,"finished"); old["version"] = 1;
        QVERIFY(write(QDir(base).filePath("latest-build.json"), QJsonDocument(old).toJson()));
        QVERIFY(write(QDir(base).filePath("history-v2.json"), QJsonDocument(QJsonObject{{"version",2},{"runs",QJsonArray{run(id,"running")}}}).toJson()));
        auto snapshot = BuildStatus::read(base, {}, now);
        QCOMPARE(snapshot.latest.size(), 1);
        QVERIFY(snapshot.running.isEmpty()); // Exact completion overrides a delayed heartbeat.
        QVERIFY(write(QDir(base).filePath("history-v2.json"), QByteArray(64*1024+1,'x')));
        snapshot = BuildStatus::read(base, {}, now);
        QCOMPARE(snapshot.latest.size(), 1);
        QVERIFY(snapshot.running.isEmpty());
    }
};
QTEST_GUILESS_MAIN(BuildStatusTest)
#include "build_status_test.moc"
