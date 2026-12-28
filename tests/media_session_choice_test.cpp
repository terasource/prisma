#include "media_source.h"
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QTest>
#include <QTemporaryFile>
#include <QUrl>

class FakeEndpoint final : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
public:
    int plays = 0;
public Q_SLOTS:
    void PlayPause() { ++plays; }
};

class MediaSessionChoiceTest final : public QObject
{
    Q_OBJECT
    static QVariantMap state(bool playing = true)
    {
        return {{"available", true}, {"playing", playing}, {"playable", true}, {"pausable", true},
                {"previous", true}, {"next", false}, {"canSeek", true}, {"duration", 200000},
                {"position", 10000}, {"trackPath", "/track/1"}, {"player", "Fixture"}};
    }

private Q_SLOTS:
    void explicitLockAndAutoSelection()
    {
        const auto a = mediaSessionId("org.mpris.MediaPlayer2.alpha", ":1.10");
        const auto b = mediaSessionId("org.mpris.MediaPlayer2.beta", ":1.11");
        QVERIFY(!a.isEmpty());
        QCOMPARE(mediaSessionOwner(a), ":1.10");
        QVERIFY(mediaSessionId("org.mpris.MediaPlayer2.beta", "org.mpris.MediaPlayer2.beta").isEmpty());
        QVERIFY(mediaSessionId("bad", ":1.2").isEmpty());
        QMap<QString, QVariantMap> players{{a, state(false)}, {b, state()}};
        QCOMPARE(chooseMediaSession(players, {}, a), b);
        QCOMPARE(chooseMediaSession(players, a, b), a); // Explicit paused source sticks.
        players.remove(a);
        QVERIFY(chooseMediaSession(players, a, b).isEmpty()); // No implicit fallback.
        QCOMPARE(chooseMediaSession(players, {}, a), b);
        const auto restarted = mediaSessionId("org.mpris.MediaPlayer2.alpha", ":1.99");
        players.insert(restarted, state());
        QVERIFY(chooseMediaSession(players, a, b).isEmpty()); // New owner is not the old session.
        QCOMPARE(chooseMediaSession(players, {}, b), b);
        QCOMPARE(mediaSourceRows(players).size(), 2);
        const auto chromium = mediaSessionId("org.mpris.MediaPlayer2.chromium.instance1", ":1.12");
        const auto extension = mediaSessionId("org.mpris.MediaPlayer2.plasma-browser-integration", ":1.13");
        auto browserState = state(), extensionState = state();
        browserState["title"] = "Different tab";
        extensionState["title"] = "Playing elsewhere";
        QMap<QString, QVariantMap> browsers{{chromium, browserState}, {extension, extensionState}};
        QCOMPARE(chooseMediaSession(browsers, {}, chromium), chromium);
        browsers[extension]["title"] = "Different tab";
        QCOMPARE(chooseMediaSession(browsers, {}, chromium), extension);
        QCOMPARE(chooseMediaSession(browsers, chromium, extension), chromium);
        QCOMPARE(mediaSourceRows(browsers).size(), 2);
    }

    void exactPausedCompanionLocalArtwork()
    {
        QTemporaryFile file;
        QVERIFY(file.open());
        QVERIFY(file.write("local fixture") > 0);
        QVERIFY(file.flush());
        const auto art = QUrl::fromLocalFile(file.fileName());
        const auto chromium = mediaSessionId("org.mpris.MediaPlayer2.chromium.instance497311", ":1.12");
        const auto extension = mediaSessionId("org.mpris.MediaPlayer2.plasma-browser-integration", ":1.13");
        auto browser = state(false), donor = state(false);
        browser["sourceId"] = chromium;
        browser["title"] = "Example track - YouTube";
        browser["coverTitle"] = "Example track - YouTube";
        browser["coverLengthUs"] = qint64(215621000);
        browser["artwork"] = QUrl();
        browser["cover"] = QUrl();
        donor["sourceId"] = extension;
        donor["title"] = "Example track";
        donor["coverTitle"] = "Example track";
        donor["coverLengthUs"] = qint64(215621000);
        donor["coverBrowserPid"] = 497311;
        donor["address"] = "https://www.youtube.com/watch?v=VgIwbQw4X2o";
        donor["artwork"] = art;
        donor["trackPath"] = "/different/track";
        donor["position"] = 12000;
        donor["cover"] = art;
        const QMap<QString, QVariantMap> players{{chromium, browser}, {extension, donor}};
        QCOMPARE(chooseMediaSession(players, chromium, extension), chromium);
        QCOMPARE(chooseMediaSession(players, {}, chromium), chromium);
        const auto enriched = mediaWithLocalCover(players, chromium);
        QCOMPARE(enriched.value("artwork").toUrl(), art);
        QCOMPARE(enriched.value("cover").toUrl(), art);
        QCOMPARE(enriched.value("sourceId"), browser.value("sourceId"));
        QCOMPARE(enriched.value("trackPath"), browser.value("trackPath"));
        QCOMPARE(enriched.value("position"), browser.value("position"));
        QCOMPARE(enriched.value("playing"), browser.value("playing"));
        QVERIFY(!enriched.contains("coverTitle"));
        QVERIFY(!enriched.contains("coverLengthUs"));

        const QVariantMap changes{{"coverBrowserPid", 497312},
                 {"coverLengthUs", qint64(215621001)}, {"coverTitle", "Another track"},
                 {"address", "https://example.com/not-youtube"}, {"playing", true},
                 {"artwork", QUrl("https://example.com/image.png")}};
        for (auto change = changes.cbegin(); change != changes.cend(); ++change) {
            auto mismatched = players;
            mismatched[extension][change.key()] = change.value();
            QVERIFY2(mediaWithLocalCover(mismatched, chromium).value("cover").toUrl().isEmpty(),
                     qPrintable(change.key()));
        }
        auto ambiguous = players;
        ambiguous.insert(mediaSessionId("org.mpris.MediaPlayer2.plasma-browser-integration", ":1.14"), donor);
        QVERIFY(mediaWithLocalCover(ambiguous, chromium).value("cover").toUrl().isEmpty());
        auto existing = players;
        existing[chromium]["artwork"] = art;
        existing[chromium]["cover"] = art;
        existing[extension]["artwork"] = QUrl();
        QCOMPARE(mediaWithLocalCover(existing, chromium).value("cover").toUrl(), art);
        QCOMPARE(mediaWithLocalCover(players, extension).value("trackPath"), donor.value("trackPath"));
        QVERIFY(mediaWithLocalCover(players, "missing").isEmpty());
    }

    void capabilityAndUnknownTimeline()
    {
        auto media = state();
        QVERIFY(mediaCommandAllowed(media, "Previous"));
        QVERIFY(mediaCommandAllowed(media, "PlayPause"));
        QVERIFY(!mediaCommandAllowed(media, "Next"));
        QVERIFY(!mediaCommandAllowed(media, "Stop"));
        QCOMPARE(mediaSeekTarget(media, 300000).value_or(-1), 200000);
        media["duration"] = 0;
        QVERIFY(!mediaSeekTarget(media, 500).has_value());
        media["duration"] = 200000;
        media["position"] = -1;
        QVERIFY(!mediaSeekTarget(media, 500).has_value());
        media["position"] = 10;
        media["trackPath"] = "";
        QVERIFY(!mediaSeekTarget(media, 500).has_value());
        media["trackPath"] = "/org/mpris/MediaPlayer2/TrackList/NoTrack";
        QVERIFY(!mediaSeekTarget(media, 500).has_value());
        media["pausable"] = false;
        QVERIFY(!mediaCommandAllowed(media, "PlayPause"));
    }

    void resolvedOwnerAndExactOwnerRoute()
    {
        // CTest wraps this executable in its own dbus-run-session. Neither a
        // real player nor the caller's desktop session is used.
        const auto caller = QDBusConnection::sessionBus();
        auto first = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "media-first-fixture");
        auto second = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "media-second-fixture");
        QVERIFY(caller.isConnected() && first.isConnected() && second.isConnected());
        FakeEndpoint a, b;
        const QString service = "org.mpris.MediaPlayer2.fixture";
        const QString path = "/org/mpris/MediaPlayer2";
        QVERIFY(first.registerService(service));
        QVERIFY(first.registerObject(path, &a, QDBusConnection::ExportAllSlots));
        QVERIFY(second.registerObject(path, &b, QDBusConnection::ExportAllSlots));
        // Qt does not expose the reply sender here. Resolve the well-known
        // name before asking for its metadata, then address the unique owner.
        auto query = QDBusMessage::createMethodCall("org.freedesktop.DBus", "/org/freedesktop/DBus",
                                                   "org.freedesktop.DBus", "GetNameOwner");
        query << service;
        QDBusPendingCallWatcher identity(caller.asyncCall(query, 1000));
        QTRY_VERIFY_WITH_TIMEOUT(identity.isFinished(), 2000);
        const QDBusPendingReply<QString> resolved = identity;
        QVERIFY(!resolved.isError());
        QCOMPARE(resolved.value(), first.baseService());
        const auto id = mediaSessionId(service, resolved.value());
        QVERIFY(!id.isEmpty());
        auto original = QDBusMessage::createMethodCall(mediaSessionOwner(id), path, "org.mpris.MediaPlayer2.Player", "PlayPause");
        original.setAutoStartService(false);
        QDBusPendingCallWatcher initial(caller.asyncCall(original, 1000));
        QTRY_VERIFY_WITH_TIMEOUT(initial.isFinished(), 2000);
        QVERIFY(!initial.isError());
        QVERIFY(first.unregisterService(service));
        QVERIFY(second.registerService(service));
        auto exact = QDBusMessage::createMethodCall(mediaSessionOwner(id), path, "org.mpris.MediaPlayer2.Player", "PlayPause");
        exact.setAutoStartService(false);
        QDBusPendingCallWatcher command(caller.asyncCall(exact, 1000));
        QTRY_VERIFY_WITH_TIMEOUT(command.isFinished(), 2000);
        QVERIFY(!command.isError());
        QCOMPARE(a.plays, 2);
        QCOMPARE(b.plays, 0);
        second.unregisterService(service);
        QDBusConnection::disconnectFromBus("media-first-fixture");
        QDBusConnection::disconnectFromBus("media-second-fixture");
    }
};
QTEST_GUILESS_MAIN(MediaSessionChoiceTest)
#include "media_session_choice_test.moc"
