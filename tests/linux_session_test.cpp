#include "../src/native/linux_session.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusVirtualObject>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>
#include <QtConcurrent>

namespace {
class Player final : public QDBusVirtualObject {
public:
    QString track = "/track/one";
    bool playing = true, controllable = true;
    int commands = 0;
    qint64 seek = -1;
    QString introspect(const QString &) const override { return {}; }
    bool handleMessage(const QDBusMessage &message, const QDBusConnection &bus) override {
        if (message.member() == "GetAll") {
            const QVariantMap metadata{{"xesam:title", "Fixture track"}, {"xesam:artist", QStringList{"Example artist"}},
                {"mpris:length", qint64(120000000)}, {"mpris:trackid", QVariant::fromValue(QDBusObjectPath(track))}};
            const QVariantMap info{{"Metadata", metadata}, {"Position", qint64(30000000)}, {"PlaybackStatus", playing ? "Playing" : "Paused"},
                {"CanControl", controllable}, {"CanPlay", true}, {"CanPause", true}, {"CanSeek", true},
                {"CanGoNext", true}, {"CanGoPrevious", false}};
            bus.send(message.createReply(QVariant::fromValue(info)));
            return true;
        }
        if (message.member() == "SetPosition") { seek = message.arguments().value(1).toLongLong(); ++commands; }
        else if (message.member() == "Next" || message.member() == "PlayPause" || message.member() == "Previous") ++commands;
        else return false;
        bus.send(message.createReply());
        return true;
    }
};

QVariantMap sample(const QString &command = {}, qint64 position = 0, QVariantMap expected = {})
{
    auto future = QtConcurrent::run([command, position, expected] {
        return command.isEmpty() ? LinuxSession::media() : LinuxSession::mediaFor(expected, command, position);
    });
    QElapsedTimer elapsed; elapsed.start();
    while (!future.isFinished() && elapsed.elapsed() < 3000) QTest::qWait(5);
    if (!future.isFinished()) qFatal("Portable session sample timed out");
    return future.result();
}
}

class LinuxSessionTest final : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void exactOwnerAndTrack() {
        const auto name = QStringLiteral("org.mpris.MediaPlayer2.prismaFixture");
        auto old = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "portable-old");
        auto replacement = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "portable-replacement");
        Player first, second;
        QVERIFY(old.registerVirtualObject("/org/mpris/MediaPlayer2", &first));
        QVERIFY(replacement.registerVirtualObject("/org/mpris/MediaPlayer2", &second));
        QVERIFY(old.registerService(name));
        const auto displayed = sample();
        QVERIFY(displayed.value("available").toBool());
        QCOMPARE(displayed.value("title").toString(), "Fixture track");
        QCOMPARE(displayed.value("duration").toLongLong(), 120000);
        QCOMPARE(displayed.value("position").toLongLong(), 30000);
        QVERIFY(displayed.value("sourceId").toString().endsWith(old.baseService()));
        QCOMPARE(sample("Seek", 200000, displayed).value("sourceId"), displayed.value("sourceId"));
        QCOMPARE(first.seek, 120000000);
        QCOMPARE(first.commands, 1);
        first.track = "/track/two";
        sample("Seek", 1000, displayed);
        QCOMPARE(first.commands, 1); // stale track
        auto current = sample();
        first.controllable = false;
        sample("Next", 0, current);
        QCOMPARE(first.commands, 1); // freshly disabled
        QVERIFY(old.unregisterService(name));
        QVERIFY(replacement.registerService(name));
        sample("Next", 0, current);
        QCOMPARE(second.commands, 0); // replacement never receives old commands
        current = sample();
        QVERIFY(current.value("sourceId").toString().endsWith(replacement.baseService()));
        sample("Previous", 0, current);
        QCOMPARE(second.commands, 0);
        sample("Next", 0, current);
        QCOMPARE(second.commands, 1);
        QVERIFY(replacement.unregisterService(name));
        QVERIFY(sample().isEmpty());
        old.unregisterObject("/org/mpris/MediaPlayer2");
        replacement.unregisterObject("/org/mpris/MediaPlayer2");
        QDBusConnection::disconnectFromBus("portable-old");
        QDBusConnection::disconnectFromBus("portable-replacement");
    }
    void strictAudioReadAndWrites() {
        // Dedicated fake wpctl fixture; no real daemon or device is queried.
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        QFile program(directory.filePath("wpctl"));
        QVERIFY(program.open(QIODevice::WriteOnly));
        program.write(R"(#!/bin/sh
printf '%s %s %s\n' "$1" "$2" "$3" >> "$0.log"
case "$1 $2 $3" in
"get-volume @DEFAULT_AUDIO_SINK@ ") echo "Volume: 0.42 [MUTED]" ;;
"get-volume @DEFAULT_AUDIO_SOURCE@ ") echo "Volume: 1.00" ;;
"set-mute @DEFAULT_AUDIO_SINK@ 0"|"set-volume @DEFAULT_AUDIO_SINK@ 100%"|"set-mute @DEFAULT_AUDIO_SOURCE@ 1") exit 0 ;;
*) exit 1 ;;
esac
)");
        QVERIFY(program.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
        program.close();
        const auto original = qgetenv("PATH");
        qputenv("PATH", directory.path().toUtf8());
        const auto observed = LinuxSession::readings();
        QCOMPARE(observed.value("volume").toInt(), 42);
        QVERIFY(observed.value("muted").toBool());
        QCOMPARE(observed.value("micMuted").toBool(), false);
        LinuxSession::setVolume(1000, false);
        QVERIFY(LinuxSession::setMicMuted(true));
        QFile log(program.fileName() + ".log");
        QVERIFY(log.open(QIODevice::ReadOnly));
        const auto operations = log.readAll();
        QVERIFY(operations.contains("set-volume @DEFAULT_AUDIO_SINK@ 100%\n"));
        QVERIFY(operations.contains("set-mute @DEFAULT_AUDIO_SINK@ 0\n"));
        QVERIFY(operations.contains("set-mute @DEFAULT_AUDIO_SOURCE@ 1\n"));
        QVERIFY(!operations.contains("1000%"));
        log.close();
        QVERIFY(program.open(QIODevice::WriteOnly | QIODevice::Truncate));
        program.write("#!/bin/sh\necho 'Volume: invalid [MUTED]'\n");
        program.close();
        const auto malformed = LinuxSession::readings();
        QVERIFY(!malformed.contains("volume"));
        QVERIFY(!malformed.contains("micMuted"));
        QVERIFY(QFile::remove(program.fileName()));
        const auto unavailable = LinuxSession::readings();
        QVERIFY(!unavailable.contains("volume"));
        QVERIFY(!unavailable.contains("muted"));
        QVERIFY(!unavailable.contains("micMuted"));
        QVERIFY(!LinuxSession::setMicMuted(false));
        qputenv("PATH", original);
    }
};
QTEST_GUILESS_MAIN(LinuxSessionTest)
#include "linux_session_test.moc"
