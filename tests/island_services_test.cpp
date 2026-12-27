#include "device_studio.h"
#include "island_chat.h"
#include "planner.h"
#include "backup.h"
#include "day_log.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QtTest>
#include <QWebSocketServer>

class IslandServicesTest : public QObject
{
    Q_OBJECT
    QTemporaryDir settings;
private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(settings.isValid());
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, settings.path());
        QCoreApplication::setOrganizationName("PrizmaFixture");
        QCoreApplication::setApplicationName("IslandTests");
    }

    void plannerSurvivesReopen()
    {
        Planner planner;
        QVERIFY(!planner.addTask(" "));
        QVERIFY(planner.addTask("Dosyaları incele"));
        const auto id = planner.tasks().first().toMap().value("id").toString();
        QVERIFY(planner.setCompleted(id, true));
        QVERIFY(!planner.addEvent("2026-02-30", "11:15", "Toplantı"));
        QVERIFY(planner.addEvent("2026-12-24", "11:15", "Toplantı"));
        Planner reopened;
        QVERIFY(reopened.tasks().first().toMap().value("completed").toBool());
        const auto event = reopened.events().first().toMap();
        QCOMPARE(event.value("date").toString(), "2026-12-24");
        QCOMPARE(event.value("time").toString(), "11:15");
        QVERIFY(reopened.removeEvent(event.value("id").toString()));
        QVERIFY(reopened.removeTask(id));
        QVERIFY(reopened.events().isEmpty() && reopened.tasks().isEmpty());
    }

    void backupsReturnEverythingAndRefuseOtherFiles()
    {
        QTemporaryDir place;
        const auto config = place.filePath("config"), data = place.filePath("data"), target = place.filePath("Belgeler");
        const auto write = [](const QString &path, const QByteArray &bytes) {
            QDir().mkpath(QFileInfo(path).path());
            QFile file(path);
            QVERIFY(file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size());
        };
        write(config + "/window-profiles.json", R"([{"id":"a","x":1.5}])");
        write(data + "/notes.json", R"([{"id":"n","text":"süt"}])");
        QSettings settings;
        settings.setValue("notch/dockSize", 85);
        settings.setValue("notch/widgets", QVariantList{"battery", QVariantMap{{"a", 1}}});
        settings.setValue("runtime/hidOsd", true);
        Backup backup(config, data, target);
        const auto file = backup.create();
        QVERIFY(file.isLocalFile());
        QVERIFY(!(QFile::permissions(file.toLocalFile()) & QFile::ReadOther));
        QCOMPARE(backup.inspect(file).value("notes").toInt(), 1);
        QCOMPARE(backup.inspect(file).value("profiles").toInt(), 1);
        settings.setValue("notch/dockSize", 60);
        settings.setValue("notch/later", "x");
        settings.setValue("runtime/hidOsd", false);
        settings.sync();
        write(data + "/notes.json", "[]");
        QVERIFY(backup.restore(file));
        settings.sync();
        QCOMPARE(settings.value("notch/dockSize").toInt(), 85);
        QCOMPARE(settings.value("notch/widgets").toList().at(1).toMap().value("a").toInt(), 1);
        QVERIFY(!settings.contains("notch/later"));
        QCOMPARE(settings.value("runtime/hidOsd").toBool(), false);
        QFile notes(data + "/notes.json");
        QVERIFY(notes.open(QIODevice::ReadOnly) && notes.readAll().contains("süt"));
        QCOMPARE(QDir(target).entryList({"Prizma-geri-yuklemeden-once-*.json"}).size(), 1);
        write(place.filePath("other.json"), R"({"format":"else"})");
        QVERIFY(!backup.restore(QUrl::fromLocalFile(place.filePath("other.json"))));
        QVERIFY(!backup.inspect(QUrl("https://example.org/x.json")).value("valid").toBool());
        QCOMPARE(settings.value("notch/dockSize").toInt(), 85);
        settings.clear();
    }

    void remindersKeepTheirMoment()
    {
        Planner planner;
        const auto soon = QDateTime::currentMSecsSinceEpoch() + 90500;
        QVERIFY(!planner.addReminder(double(soon), " ") && !planner.addReminder(5, "geçmiş"));
        QVERIFY(planner.addReminder(double(soon), "Çayı kapat"));
        const auto reminder = planner.events().first().toMap();
        QCOMPARE(reminder.value("at").toLongLong(), soon);
        QCOMPARE(reminder.value("kind").toString(), "reminder");
        QVERIFY(planner.removeEvent(reminder.value("id").toString()));
    }

    void meetingLinksAreWebAddressesOnly()
    {
        QCOMPARE(Planner::webLink(" meet.google.com/abc-defg-hij "), "https://meet.google.com/abc-defg-hij");
        QCOMPARE(Planner::webLink("https://zoom.us/j/1?pwd=x"), "https://zoom.us/j/1?pwd=x");
        for (const auto *bad : {"", "file:///etc/passwd", "javascript:alert(1)", "https://zoom.us@evil.example/", "iki kelime.com", "localhost"})
            QVERIFY2(Planner::webLink(bad).isEmpty(), bad);
        Planner planner;
        QVERIFY(!planner.addEvent("2026-12-24", "11:15", "Toplantı", "file:///etc/passwd"));
        QVERIFY(planner.events().isEmpty());
        QVERIFY(planner.addEvent("2026-12-24", "11:15", "Toplantı", "meet.google.com/abc"));
        const auto event = planner.events().first().toMap();
        QCOMPARE(event.value("link").toString(), "https://meet.google.com/abc");
        QVERIFY(planner.removeEvent(event.value("id").toString()));
        QVERIFY(!planner.joinEvent(event.value("id").toString()));
    }

    void dayLogCountsOnlyTimeAtTheScreen()
    {
        QDateTime now(QDate(2026, 12, 25), QTime(23, 30));
        const auto file = settings.filePath("day/day.json");
        const auto clock = [&now] { return now; };
        const auto later = [&now](DayLog &log, int seconds) { now = now.addSecs(seconds); log.refresh(); };
        { DayLog unavailable({}, true, nullptr, clock); QVERIFY(!unavailable.available()); }
        {
            DayLog log(file, true, nullptr, clock);
            QVERIFY(log.available());
            later(log, 60); // Nothing in front.
            QCOMPARE(log.seconds(), 0);
            log.setForeground("org.kde.kate", "/home/x/Prizma");
            later(log, 60);
            log.setForeground("org.kde.konsole", "/home/x/Prizma");
            later(log, 60);
            log.setForeground("firefox", {});
            later(log, 30);
            QCOMPARE(log.entries().size(), 2);
            const auto first = log.entries().first().toMap();
            QCOMPARE(first.value("name").toString(), "Prizma");
            QCOMPARE(first.value("seconds").toInt(), 120);
            log.setIdle(true);
            later(log, 60);
            log.setLocked(true);
            log.setIdle(false);
            later(log, 60);
            log.setLocked(false);
            later(log, 3600 / 12); // Asleep: longer than two ticks.
            QCOMPARE(log.seconds(), 150);
            log.setEnabled(false);
            later(log, 60);
            QCOMPARE(log.seconds(), 150);
        }
        now = QDateTime(QDate(2026, 12, 25), QTime(23, 59, 30));
        DayLog log(file, true, nullptr, clock);
        QCOMPARE(log.seconds(), 150);
        QCOMPARE(QFile::permissions(file) & (QFile::ReadGroup | QFile::ReadOther), QFile::Permissions());
        log.setForeground("firefox", {});
        later(log, 60); // Past midnight only the new day's part counts.
        QCOMPARE(log.seconds(), 30);
        QCOMPARE(log.week().size(), 7);
        QCOMPARE(log.week().at(5).toMap().value("seconds").toInt(), 180); // Yesterday, up to midnight.
        QCOMPARE(log.weekEntries().first().toMap().value("name").toString(), "Prizma");
        {
            auto later = now.addDays(3);
            DayLog after(file, true, nullptr, [&later] { return later; });
            QCOMPARE(after.seconds(), 0);
            QCOMPARE(after.week().at(2).toMap().value("seconds").toInt(), 180);
            later = later.addDays(9);
            DayLog longAfter(settings.filePath("day/none.json"), true, nullptr, [&later] { return later; });
            QVERIFY(longAfter.weekEntries().isEmpty());
        }
        log.clear();
        QVERIFY(!log.weekEntries().isEmpty());
        log.clear(true);
        QVERIFY(log.weekEntries().isEmpty());
        QVERIFY(log.entries().isEmpty());
        DayLog reopened(file, true, nullptr, clock);
        QCOMPARE(reopened.seconds(), 0);
    }

    void mixerListsEachProgramOnce()
    {
        const auto streams = QJsonDocument::fromJson(R"([
            {"index":1,"mute":false,"volume":{"l":{"value":32768}},"properties":{"application.name":"Firefox"}},
            {"index":2,"mute":true,"volume":{"l":{"value":65536}},"properties":{"application.name":"Firefox"}},
            {"index":3,"mute":true,"volume":{"l":{"value":0}},"properties":{"application.name":"WEBRTC VoiceEngine","application.process.binary":"Discord"}},
            {"index":4,"mute":false,"volume":{},"properties":{"application.name":"libcanberra","media.role":"event"}}])").array();
        const auto players = DeviceStudio::players(streams);
        QCOMPARE(players.size(), 2);
        const auto call = players[0].toMap(), browser = players[1].toMap();
        QCOMPARE(call.value("name").toString(), "Discord");
        QVERIFY(call.value("muted").toBool());
        QCOMPARE(browser.value("indexes").toList(), (QVariantList{1, 2}));
        QCOMPARE(browser.value("volume").toInt(), 100);
        QVERIFY(!browser.value("muted").toBool());
    }

    void localChatRoundTrip()
    {
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        qputenv("OLLAMA_HOST", "127.0.0.1:" + QByteArray::number(server.serverPort()));
        IslandChat chat;
        chat.configure("Ollama", "fixture-model", {});
        QVERIFY(chat.send("Merhaba"));
        QTRY_VERIFY(server.hasPendingConnections());
        auto *socket = server.nextPendingConnection();
        QTRY_VERIFY(socket->bytesAvailable() > 0);
        const auto request = socket->readAll();
        QVERIFY(request.startsWith("POST /api/chat "));
        QVERIFY(request.contains("fixture-model") && request.contains("Merhaba"));
        QVERIFY(!request.contains("Authorization:"));
        const QByteArray body = R"({"message":{"role":"assistant","content":"Selam"}})";
        socket->write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: "
            + QByteArray::number(body.size()) + "\r\nConnection: close\r\n\r\n" + body);
        socket->disconnectFromHost();
        QTRY_VERIFY(!chat.busy());
        QCOMPARE(chat.messages().last().toMap().value("content").toString(), "Selam");
        chat.configure("OpenAI", "other-model", "fixture-secret");
        QVERIFY(chat.messages().isEmpty());
        QVERIFY(chat.hasKey());
        IslandChat fresh;
        if (qEnvironmentVariableIsEmpty("OPENAI_API_KEY"))
            QVERIFY(!fresh.hasKey());
    }

    void realObsReadOnly()
    {
        bool valid = false;
        const auto port = qEnvironmentVariableIntValue("PRIZMA_OBS_TEST_PORT", &valid);
        if (!valid || port <= 0)
            QSKIP("Real OBS is an opt-in network-isolated smoke test.");
        DeviceStudio studio;
        studio.connectObs(port, qEnvironmentVariable("PRIZMA_OBS_TEST_PASSWORD"));
        QTRY_VERIFY_WITH_TIMEOUT(studio.obsReady(), 6000);
        QTRY_VERIFY_WITH_TIMEOUT(studio.recordKnown() && studio.streamKnown(), 6000);
        QVERIFY(!studio.recording() && !studio.streaming());
        studio.disconnectObs();
        QTRY_VERIFY(!studio.obsReady());
    }

    void obsRecordAndStreamCommands()
    {
        QWebSocketServer server("fixture", QWebSocketServer::NonSecureMode);
        QVERIFY(server.listen(QHostAddress::LocalHost));
        DeviceStudio studio;
        studio.connectObs(server.serverPort(), {});
        QTRY_VERIFY(server.hasPendingConnections());
        QScopedPointer<QWebSocket> peer(server.nextPendingConnection());
        QStringList commands;
        bool identified = false;
        connect(peer.data(), &QWebSocket::textMessageReceived, this, [&](const QString &message) {
            const auto packet = QJsonDocument::fromJson(message.toUtf8()).object();
            if (packet.value("op").toInt() == 1)
                identified = true;
            if (packet.value("op").toInt() == 6) {
                const auto data = packet.value("d").toObject();
                const auto type = data.value("requestType").toString();
                commands.append(type);
                if (type.startsWith("Get")) {
                    const QJsonObject reply{{"op", 7}, {"d", QJsonObject{
                        {"requestId", data.value("requestId")}, {"requestType", type},
                        {"requestStatus", QJsonObject{{"result", true}}}, {"responseData", QJsonObject{{"outputActive", false}}}}}};
                    peer->sendTextMessage(QString::fromUtf8(QJsonDocument(reply).toJson(QJsonDocument::Compact)));
                }
            }
        });
        peer->sendTextMessage(R"({"op":0,"d":{"rpcVersion":1}})");
        QTRY_VERIFY(identified);
        peer->sendTextMessage(R"({"op":2,"d":{"negotiatedRpcVersion":1}})");
        QTRY_VERIFY(studio.obsReady());
        QTRY_VERIFY(studio.recordKnown() && studio.streamKnown());
        QVERIFY(!commands.contains("StartStream") && !commands.contains("StartRecord"));
        studio.setObsOutput(false, true);
        studio.setObsOutput(false, true);
        studio.setObsOutput(false, false);
        QVERIFY(studio.recordPending());
        studio.setObsOutput(true, true);
        QTRY_VERIFY(commands.contains("StartStream") && commands.contains("StartRecord"));
        QCOMPARE(commands.count("StartRecord"), 1);
        QCOMPARE(commands.count("StopRecord"), 0);
        peer->sendTextMessage(R"({"op":5,"d":{"eventType":"RecordStateChanged","eventData":{"outputActive":true}}})");
        QTRY_VERIFY(studio.recording() && !studio.recordPending());
        peer->sendTextMessage(R"({"op":5,"d":{"eventType":"StreamStateChanged","eventData":{"outputActive":true}}})");
        QTRY_VERIFY(studio.streaming());
        studio.setObsOutput(true, false);
        studio.setObsOutput(false, false);
        QTRY_VERIFY(commands.contains("StopStream") && commands.contains("StopRecord"));
        studio.disconnectObs();
        QTRY_VERIFY(!studio.obsReady());
        QCOMPARE(studio.obsConnection(), QStringLiteral("disconnected"));
        QVERIFY(!studio.streamKnown() && !studio.recordKnown() && !studio.streamPending() && !studio.recordPending());
    }

    void obsRejectsAuthenticationAndReconnects()
    {
        QWebSocketServer server("fixture", QWebSocketServer::NonSecureMode);
        QVERIFY(server.listen(QHostAddress::LocalHost));
        DeviceStudio studio;
        studio.connectObs(server.serverPort(), QStringLiteral("fixture-password"));
        QTRY_VERIFY(server.hasPendingConnections());
        QScopedPointer<QWebSocket> first(server.nextPendingConnection());
        QSignalSpy response(first.data(), &QWebSocket::textMessageReceived);
        first->sendTextMessage(R"({"op":0,"d":{"rpcVersion":1,"authentication":{"salt":"fixture-salt","challenge":"fixture-challenge"}}})");
        QTRY_COMPARE(response.count(), 1);
        const auto identify = QJsonDocument::fromJson(response.first().first().toString().toUtf8()).object();
        const auto proof = identify.value("d").toObject().value("authentication").toString();
        QVERIFY(!proof.isEmpty() && !proof.contains("fixture-password"));
        first->close(static_cast<QWebSocketProtocol::CloseCode>(4009), QStringLiteral("server-controlled diagnostic"));
        QTRY_COMPARE(studio.obsConnection(), QStringLiteral("auth-failed"));
        const auto failedAt = studio.obsConnectionAt();
        QVERIFY(failedAt > 0);
        QVERIFY(!studio.obsState().contains("server-controlled") && !studio.obsReady());

        studio.connectObs(server.serverPort(), {});
        QTRY_VERIFY(server.hasPendingConnections());
        QScopedPointer<QWebSocket> again(server.nextPendingConnection());
        QSignalSpy reidentified(again.data(), &QWebSocket::textMessageReceived);
        again->sendTextMessage(R"({"op":0,"d":{"rpcVersion":1}})");
        QTRY_COMPARE(reidentified.count(), 1);
        again->sendTextMessage(R"({"op":2,"d":{"negotiatedRpcVersion":1}})");
        QTRY_VERIFY(studio.obsReady());
        QCOMPARE(studio.obsConnection(), QStringLiteral("connected"));
        QVERIFY(studio.obsConnectionAt() >= failedAt);
        studio.disconnectObs();
        QTRY_COMPARE(again->state(), QAbstractSocket::UnconnectedState);
    }

    void obsRejectsIncompatibleVersionAndTimesOut()
    {
        QWebSocketServer server("fixture", QWebSocketServer::NonSecureMode);
        QVERIFY(server.listen(QHostAddress::LocalHost));
        DeviceStudio studio;
        studio.connectObs(server.serverPort(), {});
        QTRY_VERIFY(server.hasPendingConnections());
        QScopedPointer<QWebSocket> legacy(server.nextPendingConnection());
        legacy->sendTextMessage(R"({"op":0,"d":{"rpcVersion":0}})");
        QTRY_COMPARE(studio.obsConnection(), QStringLiteral("incompatible"));
        QVERIFY(!studio.obsReady());

        studio.connectObs(server.serverPort(), {});
        QTRY_VERIFY(server.hasPendingConnections());
        QScopedPointer<QWebSocket> silent(server.nextPendingConnection());
        QVERIFY(studio.obsConnecting());
        QTRY_COMPARE_WITH_TIMEOUT(studio.obsConnection(), QStringLiteral("timeout"), 5000);
        QVERIFY(!studio.obsReady() && !studio.obsConnecting());
    }
};

QTEST_GUILESS_MAIN(IslandServicesTest)
#include "island_services_test.moc"
