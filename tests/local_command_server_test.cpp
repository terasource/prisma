#include "agent/local_command_server.h"
#include <QFileInfo>
#include <QElapsedTimer>
#include <QFile>
#include <memory>
#include <QJsonDocument>
#include <QLocalSocket>
#include <QTemporaryDir>
#include <QTest>
#include <QUuid>

namespace {
const QByteArray capabilities = R"({"version":1,"id":"test","method":"capabilities","params":{}})";
const QByteArray preview = R"({"version":1,"id":"test","method":"preview","params":{"action":"theme.select","arguments":{"themeId":"aksam"}}})";
const QByteArray apply = R"({"version":1,"id":"test","method":"apply","params":{"token":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}})";
QJsonObject request(LocalAgent::Server &server, const QByteArray &bytes)
{
    QLocalSocket socket;
    socket.connectToServer(server.fullName());
    QElapsedTimer timer; timer.start();
    while (socket.state() == QLocalSocket::ConnectingState && timer.elapsed() < 1000) QTest::qWait(1);
    if (socket.state() != QLocalSocket::ConnectedState) return {};
    socket.write(bytes);
    QByteArray data;
    while (timer.elapsed() < 2000) {
        QTest::qWait(1);
        data += socket.readAll();
        if (socket.state() == QLocalSocket::UnconnectedState) break;
    }
    return QJsonDocument::fromJson(data).object();
}
}
class LocalCommandTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void policy() {
        int calls = 0;
        auto controller = [&](const QString &action, const QJsonObject &args) {
            ++calls;
            return action == "theme.select" && args.value("themeId") == "aksam" ? LocalAgent::PreviewDecision::Accepted : LocalAgent::PreviewDecision::Unsupported;
        };
        QCOMPARE(LocalAgent::handleRequest(capabilities, controller).value("result").toObject().value("mode").toString(), QString("fixture-only"));
        QCOMPARE(LocalAgent::handleRequest(preview, controller).value("result").toObject().value("status").toString(), QString("preview-only"));
        QCOMPARE(calls, 1);
        QCOMPARE(LocalAgent::handleRequest(apply, controller).value("error").toString(), QString("unsupported_method"));
        for (const auto &bad : {QByteArray("{}"), preview + '\n' + preview,
            QByteArray(R"({"version":1,"id":"test","method":"preview","params":{"action":"theme.select","arguments":{"themeId":"aksam","approved":true}}})"),
            QByteArray(R"({"version":1,"id":"test","method":"capabilities","params":{},"\u0069d":"test"})"),
            QByteArray(LocalAgent::maxRequestBytes+1, 'x')}) QVERIFY(LocalAgent::handleRequest(bad, controller).contains("error"));
        QCOMPARE(calls, 1);
        auto exact = capabilities;
        exact.append(QByteArray(LocalAgent::maxRequestBytes-exact.size(),' '));
        QVERIFY(LocalAgent::handleRequest(exact).contains("result"));
        exact.append(' ');
        QVERIFY(LocalAgent::handleRequest(exact).contains("error"));
    }
    void framedSocket() {
        QTemporaryDir temp;
        QVERIFY(temp.isValid());
        LocalAgent::Server server([](const QString &, const QJsonObject &) { return LocalAgent::PreviewDecision::Accepted; });
        QVERIFY(!server.listening());
#ifdef Q_OS_WIN
        const auto endpoint = QStringLiteral("prizma-qa-") + QUuid::createUuid().toString(QUuid::Id128);
#else
        const auto endpoint = temp.filePath("socket");
#endif
#ifndef Q_OS_WIN
        QFile occupied(endpoint);
        QVERIFY(occupied.open(QIODevice::WriteOnly));
        occupied.write("keep me"); occupied.close();
        QVERIFY(!server.start(endpoint));
        QVERIFY(occupied.open(QIODevice::ReadOnly));
        QCOMPARE(occupied.readAll(), QByteArray("keep me"));
        occupied.close(); QVERIFY(occupied.remove());
#endif
        QVERIFY(server.start(endpoint));
#ifndef Q_OS_WIN
        QVERIFY(!(QFileInfo(server.fullName()).permissions() & (QFileDevice::ReadGroup | QFileDevice::WriteGroup | QFileDevice::ReadOther | QFileDevice::WriteOther)));
#endif
        LocalAgent::Server contender;
#ifndef Q_OS_WIN
        QVERIFY(!contender.start(endpoint));
#endif
        QCOMPARE(request(server, capabilities+'\n').value("result").toObject().value("mode").toString(), QString("fixture-only"));
        QCOMPARE(request(server, preview+'\n').value("result").toObject().value("status").toString(), QString("preview-only"));
        QCOMPARE(request(server, preview+'\n'+preview+'\n').value("error").toString(), QString("invalid_frame"));
        QCOMPARE(request(server, QByteArray(LocalAgent::maxRequestBytes+1,'x')+'\n').value("error").toString(), QString("invalid_frame"));
        QList<std::shared_ptr<QLocalSocket>> clients;
        for (int i = 0; i < LocalAgent::maxClients; ++i) {
            auto client = std::make_shared<QLocalSocket>();
            client->connectToServer(server.fullName());
            QTRY_COMPARE(client->state(), QLocalSocket::ConnectedState);
            QTest::qWait(10);
            clients.append(client);
        }
        QLocalSocket extra;
        extra.connectToServer(server.fullName());
        QTest::qWait(50);
        QTRY_COMPARE(extra.state(), QLocalSocket::UnconnectedState);
        for (const auto &client : clients) client->abort();
        QTest::qWait(20);
        QLocalSocket idle;
        idle.connectToServer(server.fullName());
        QTRY_COMPARE(idle.state(), QLocalSocket::ConnectedState);
        idle.write("{");
        QTRY_COMPARE_WITH_TIMEOUT(idle.state(), QLocalSocket::UnconnectedState, LocalAgent::deadlineMs + 1000);
        server.stop();
        QVERIFY(!server.listening());
    }
};
QTEST_GUILESS_MAIN(LocalCommandTest)
#include "local_command_server_test.moc"
